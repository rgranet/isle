//
// Isle — derived from open-vibe-island (https://github.com/Octane0411/open-vibe-island)
// Both projects are licensed under the GNU General Public License v3.
// Copyright (C) 2025-2026 open-vibe-island contributors
// Copyright (C) 2026 Isle contributors
//
import Foundation

public final class ClaudeTranscriptDiscovery: @unchecked Sendable {
    private struct Candidate {
        var fileURL: URL
        var modifiedAt: Date
    }

    public static var defaultRootURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects", isDirectory: true)
    }

    private let rootURL: URL
    private let fileManager: FileManager
    private let maxAge: TimeInterval
    private let maxFiles: Int

    // Cache of parsed sessions keyed by file path, invalidated by modification
    // date. Transcript JSONL files are large and re-parsing every one on every
    // poll (every few seconds) is the app's biggest CPU/energy cost — so we only
    // touch files whose mtime changed since we last saw them, and then only read
    // the lines appended since (a live transcript changes on every poll and can
    // exceed 100 MB).
    private struct CacheEntry {
        let modifiedAt: Date
        let session: AgentSession?
        let progress: ParseProgress
    }

    /// Everything accumulated from the complete lines before `offset`.
    private struct ParseProgress {
        var offset: UInt64 = 0
        /// Last bytes before `offset`, to notice a file rewritten in place.
        var tail = Data()

        var sessionID: String
        var cwd: String?
        var timestamp: Date?
        var initialUserPrompt: String?
        var lastUserPrompt: String?
        var lastAssistantMessage: String?
        var model: String?
        var currentTool: String?
        var currentToolInputPreview: String?
        var pendingToolUses: [String: (name: String, preview: String?)] = [:]
    }
    private let cacheLock = NSLock()
    private var sessionCache: [String: CacheEntry] = [:]

    public init(
        rootURL: URL = ClaudeTranscriptDiscovery.defaultRootURL,
        fileManager: FileManager = .default,
        maxAge: TimeInterval = 86_400,
        maxFiles: Int = 40
    ) {
        self.rootURL = rootURL
        self.fileManager = fileManager
        self.maxAge = maxAge
        self.maxFiles = maxFiles
    }

    public func discoverRecentSessions(now: Date = .now) -> [AgentSession] {
        guard fileManager.fileExists(atPath: rootURL.path),
              let enumerator = fileManager.enumerator(
                at: rootURL,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
              ) else {
            return []
        }

        let cutoff = now.addingTimeInterval(-maxAge)
        var candidates: [Candidate] = []

        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension == "jsonl",
                  !fileURL.path.contains("/subagents/") else {
                continue
            }

            let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            guard values?.isRegularFile == true,
                  let modifiedAt = values?.contentModificationDate,
                  modifiedAt >= cutoff else {
                continue
            }

            candidates.append(Candidate(fileURL: fileURL, modifiedAt: modifiedAt))
        }

        let sortedCandidates = candidates
            .sorted { $0.modifiedAt > $1.modifiedAt }
            .prefix(maxFiles)

        var refreshedCache: [String: CacheEntry] = [:]
        let sessions: [AgentSession] = sortedCandidates.compactMap { candidate in
            let key = candidate.fileURL.path

            cacheLock.lock()
            let cached = sessionCache[key]
            cacheLock.unlock()

            if let cached, cached.modifiedAt == candidate.modifiedAt {
                refreshedCache[key] = cached
                return cached.session
            }

            guard let entry = parseSession(
                at: candidate.fileURL,
                modifiedAt: candidate.modifiedAt,
                resumingFrom: cached?.progress
            ) else {
                return nil
            }
            refreshedCache[key] = entry
            return entry.session
        }

        // Replace the cache wholesale so entries for files that aged out / were
        // deleted don't accumulate.
        cacheLock.lock()
        sessionCache = refreshedCache
        cacheLock.unlock()

        return sessions
    }

    private func parseSession(
        at fileURL: URL,
        modifiedAt: Date,
        resumingFrom previous: ParseProgress?
    ) -> CacheEntry? {
        // Stream the transcript line by line, so peak memory is one chunk plus the
        // accumulated session state, whatever the size of the file.
        guard let fileHandle = try? FileHandle(forReadingFrom: fileURL) else {
            return nil
        }
        defer { try? fileHandle.close() }

        var progress: ParseProgress
        if let previous, canResume(previous, in: fileHandle) {
            progress = previous
        } else {
            progress = ParseProgress(sessionID: fileURL.deletingPathExtension().lastPathComponent)
        }
        guard (try? fileHandle.seek(toOffset: progress.offset)) != nil else {
            return nil
        }

        let timestampFormatter = ISO8601DateFormatter()
        var buffer = Data()
        var reachedEnd = false
        while !reachedEnd {
            // JSONSerialization autoreleases what it creates, and nothing drains that
            // before the whole scan ends: without this pool, parsing a few large
            // transcripts peaked above 2 GB.
            autoreleasepool {
                guard let chunk = try? fileHandle.read(upToCount: Self.streamingChunkSize),
                      !chunk.isEmpty else {
                    reachedEnd = true
                    return
                }
                let searchStart = buffer.count
                buffer.append(chunk)
                consumeCompleteLines(
                    from: &buffer,
                    searchStart: searchStart,
                    into: &progress,
                    timestampFormatter: timestampFormatter
                )
            }
        }

        // Honor a final line written without a trailing newline, but don't record it
        // as read: it may still be in the middle of being written.
        var snapshot = progress
        if !buffer.isEmpty {
            autoreleasepool {
                processLine(buffer, into: &snapshot, timestampFormatter: timestampFormatter)
            }
        }

        return CacheEntry(
            modifiedAt: modifiedAt,
            session: makeSession(from: snapshot, fileURL: fileURL, fallbackUpdatedAt: modifiedAt),
            progress: progress
        )
    }

    /// Transcripts are append-only, but start over if this one was truncated or rewritten.
    private func canResume(_ progress: ParseProgress, in fileHandle: FileHandle) -> Bool {
        guard progress.offset > 0,
              let size = try? fileHandle.seekToEnd(), size >= progress.offset,
              (try? fileHandle.seek(toOffset: progress.offset - UInt64(progress.tail.count))) != nil,
              let tail = try? fileHandle.read(upToCount: progress.tail.count) else {
            return false
        }
        return tail == progress.tail
    }

    private func consumeCompleteLines(
        from buffer: inout Data,
        searchStart: Int,
        into progress: inout ParseProgress,
        timestampFormatter: ISO8601DateFormatter
    ) {
        let newline = UInt8(ascii: "\n")
        var lineStart = buffer.startIndex
        var searchIndex = buffer.startIndex + searchStart
        while let newlineIndex = buffer[searchIndex...].firstIndex(of: newline) {
            if newlineIndex > lineStart {
                processLine(buffer[lineStart..<newlineIndex], into: &progress, timestampFormatter: timestampFormatter)
            }
            lineStart = newlineIndex + 1
            searchIndex = lineStart
        }

        let consumed = lineStart - buffer.startIndex
        guard consumed > 0 else { return }
        progress.offset += UInt64(consumed)
        progress.tail = Data(buffer[..<lineStart].suffix(Self.tailLength))
        buffer = Data(buffer[lineStart...])
    }

    private func processLine(
        _ line: Data,
        into progress: inout ParseProgress,
        timestampFormatter: ISO8601DateFormatter
    ) {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else {
            return
        }

        if let value = object["sessionId"] as? String, !value.isEmpty {
            progress.sessionID = value
        }

        if let value = object["cwd"] as? String, !value.isEmpty {
            progress.cwd = value
        }

        if let timestampText = object["timestamp"] as? String,
           let timestamp = timestampFormatter.date(from: timestampText) {
            progress.timestamp = timestamp
        }

        let topLevelType = object["type"] as? String
        let message = object["message"] as? [String: Any]
        let role = message?["role"] as? String

        if role == "user" {
            if let prompt = self.promptText(from: message?["content"]) {
                if progress.initialUserPrompt == nil {
                    progress.initialUserPrompt = prompt
                }
                progress.lastUserPrompt = prompt
            }

            if let toolResultIDs = self.toolResultIDs(from: message?["content"]) {
                for toolResultID in toolResultIDs {
                    progress.pendingToolUses.removeValue(forKey: toolResultID)
                }

                if progress.pendingToolUses.isEmpty {
                    progress.currentTool = nil
                    progress.currentToolInputPreview = nil
                } else if let lastPending = progress.pendingToolUses.values.first {
                    progress.currentTool = lastPending.name
                    progress.currentToolInputPreview = lastPending.preview
                }
            }
        } else if role == "assistant" {
            if let assistantText = self.assistantText(from: message?["content"]) {
                progress.lastAssistantMessage = assistantText
            }

            if let value = message?["model"] as? String, !value.isEmpty {
                progress.model = value
            }

            if let toolUses = self.toolUses(from: message?["content"]) {
                for toolUse in toolUses {
                    progress.pendingToolUses[toolUse.id] = (name: toolUse.name, preview: toolUse.preview)
                }

                if let lastToolUse = toolUses.last {
                    progress.currentTool = lastToolUse.name
                    progress.currentToolInputPreview = lastToolUse.preview
                }
            }
        } else if topLevelType == "summary",
                  let summary = object["summary"] as? String,
                  !summary.isEmpty {
            progress.lastAssistantMessage = summary
        }
    }

    private func makeSession(
        from progress: ParseProgress,
        fileURL: URL,
        fallbackUpdatedAt: Date
    ) -> AgentSession? {
        guard let cwd = progress.cwd else {
            return nil
        }

        let workspaceName = WorkspaceNameResolver.workspaceName(for: cwd)
        let metadata = ClaudeSessionMetadata(
            transcriptPath: fileURL.path,
            initialUserPrompt: progress.initialUserPrompt,
            lastUserPrompt: progress.lastUserPrompt,
            lastAssistantMessage: progress.lastAssistantMessage,
            currentTool: progress.currentTool,
            currentToolInputPreview: progress.currentToolInputPreview,
            model: progress.model
        )
        let summary = progress.lastAssistantMessage
            ?? progress.lastUserPrompt
            ?? "Recovered Claude session in \(workspaceName)."

        return AgentSession(
            id: progress.sessionID,
            title: "Claude · \(workspaceName)",
            tool: .claudeCode,
            origin: .live,
            attachmentState: .stale,
            phase: .completed,
            summary: summary,
            updatedAt: progress.timestamp ?? fallbackUpdatedAt,
            jumpTarget: JumpTarget(
                terminalApp: "Unknown",
                workspaceName: workspaceName,
                paneTitle: "Claude \(progress.sessionID.prefix(8))",
                workingDirectory: cwd
            ),
            claudeMetadata: metadata.isEmpty ? nil : metadata
        )
    }

    private static let streamingChunkSize = 64 * 1_024
    private static let tailLength = 64

    private func promptText(from content: Any?) -> String? {
        if let text = content as? String {
            return normalizedText(text)
        }

        guard let blocks = content as? [[String: Any]] else {
            return nil
        }

        for block in blocks {
            if block["type"] as? String == "text",
               let text = block["text"] as? String,
               let normalized = normalizedText(text) {
                return normalized
            }
        }

        return nil
    }

    private func assistantText(from content: Any?) -> String? {
        guard let blocks = content as? [[String: Any]] else {
            return nil
        }

        for block in blocks {
            if block["type"] as? String == "text",
               let text = block["text"] as? String,
               let normalized = normalizedText(text) {
                return normalized
            }
        }

        return nil
    }

    private func toolResultIDs(from content: Any?) -> [String]? {
        guard let blocks = content as? [[String: Any]] else {
            return nil
        }

        let ids = blocks.compactMap { block -> String? in
            guard block["type"] as? String == "tool_result" else {
                return nil
            }

            return block["tool_use_id"] as? String
        }

        return ids.isEmpty ? nil : ids
    }

    private func toolUses(from content: Any?) -> [(id: String, name: String, preview: String?)]? {
        guard let blocks = content as? [[String: Any]] else {
            return nil
        }

        let uses = blocks.compactMap { block -> (id: String, name: String, preview: String?)? in
            guard block["type"] as? String == "tool_use",
                  let name = block["name"] as? String,
                  let id = block["id"] as? String else {
                return nil
            }

            let inputPreview: String?
            if let input = block["input"] {
                inputPreview = previewText(for: input)
            } else {
                inputPreview = nil
            }

            return (id: id, name: name, preview: inputPreview)
        }

        return uses.isEmpty ? nil : uses
    }

    private func previewText(for value: Any) -> String? {
        if let text = value as? String {
            return normalizedText(text)
        }

        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return nil
        }

        return normalizedText(text)
    }

    private func normalizedText(_ value: String) -> String? {
        let collapsed = value
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")

        guard !collapsed.isEmpty else {
            return nil
        }

        guard collapsed.count > 140 else {
            return collapsed
        }

        let endIndex = collapsed.index(collapsed.startIndex, offsetBy: 139)
        return "\(collapsed[..<endIndex])…"
    }
}
