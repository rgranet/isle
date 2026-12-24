/*
 * Isle (built on Atoll / DynamicIsland)
 * See NOTICE for details.
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import AVFoundation
import XCTest
@testable import Isle

final class BluetoothHUDAnimationTests: XCTestCase {
    /// A missing animation only shows as a plain SF Symbol, so nothing else reports it.
    func testAnimationsAreBundledAndDecodable() async throws {
        let deviceTypes: [BluetoothAudioDeviceType] = [
            .airpods, .airpodsGen3, .airpodsGen4, .airpodsPro, .airpodsPro3, .airpodsMax,
            .beatssolo, .beatsstudio
        ]

        for deviceType in deviceTypes {
            let url = try XCTUnwrap(deviceType.inlineHUDAnimationURL, "\(deviceType) has no animation")
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            let frame = try await generator.image(at: .zero).image
            XCTAssertGreaterThan(frame.width, 0, "\(deviceType)")
        }
    }
}
