#!/usr/bin/env python3
"""Three-way merge of DynamicIsland/Localizable.xcstrings for an Atoll merge.

A text merge of the catalog produces hundreds of meaningless conflicts. Run this
in the middle of `git merge upstream/atoll`, once the Swift conflicts are solved
(keys removed by one side are kept only if the code still uses them):

    ./scripts/merge-strings.py                # HEAD + MERGE_HEAD
    git add DynamicIsland/Localizable.xcstrings

Cells changed on both sides keep Isle's version. "Atoll" becomes "Isle" in keys
and values, except in AtollExtensionKit. Strings without French are listed.
"""
import json
import re
import subprocess

PATH = "DynamicIsland/Localizable.xcstrings"


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True, text=True).stdout


def rebrand(value):
    if isinstance(value, str):
        return re.sub(r"Atoll(?!ExtensionKit)", "Isle", value)
    if isinstance(value, dict):
        return {rebrand(k): rebrand(v) for k, v in value.items()}
    if isinstance(value, list):
        return [rebrand(v) for v in value]
    return value


def load(ref):
    return rebrand(json.loads(git("show", f"{ref}:{PATH}")))


def pick(base, ours, theirs):
    if ours == base:
        return theirs
    return ours if ours is not None or theirs == base else theirs


def merge_entry(base, ours, theirs):
    entry = {}
    for field in (ours.keys() | theirs.keys()) - {"localizations"}:
        value = pick(base.get(field), ours.get(field), theirs.get(field))
        if value is not None:
            entry[field] = value
    b, o, t = (e.get("localizations", {}) for e in (base, ours, theirs))
    cells = {lang: pick(b.get(lang), o.get(lang), t.get(lang)) for lang in o.keys() | t.keys()}
    cells = {lang: cell for lang, cell in sorted(cells.items()) if cell is not None}
    if cells:
        entry["localizations"] = cells
    return dict(sorted(entry.items()))


def source_code():
    text = []
    for name in git("ls-files", "-co", "--exclude-standard", "--", "DynamicIsland/*.swift").splitlines():
        try:
            with open(name, encoding="utf-8") as handle:
                text.append(handle.read())
        except FileNotFoundError:
            pass
    return "".join(text)


def main():
    base_ref = git("merge-base", "HEAD", "MERGE_HEAD").strip()
    base, ours, theirs = (load(ref) for ref in (base_ref, "HEAD", "MERGE_HEAD"))
    b, o, t = (catalog["strings"] for catalog in (base, ours, theirs))
    code = source_code()

    def used(key):
        pieces = re.split(r"%(?:\d+\$)?(?:lld|@|lf|\.\d+f|d|%)", key)
        return all(json.dumps(p, ensure_ascii=False)[1:-1] in code for p in pieces if p.strip())

    merged = {}
    for key in o.keys() | t.keys():
        if key in b and (key not in o or key not in t) and not used(key):
            print(f"dropped: {key[:90]}")
        elif key in o and key in t:
            merged[key] = merge_entry(b.get(key, {}), o[key], t[key])
        else:
            merged[key] = merge_entry({}, o.get(key, {}), t.get(key, {}))

    # Upstream's order, with Isle's own keys after the key they used to follow.
    order = [key for key in t if key in merged]
    known, previous = set(order), None
    for key in o:
        if key in merged and key not in known:
            order.insert(order.index(previous) + 1 if previous in known else 0, key)
            known.add(key)
        if key in known:
            previous = key

    catalog = {
        "sourceLanguage": theirs["sourceLanguage"],
        "strings": {key: merged[key] for key in order},
        "version": theirs["version"],
    }
    text = json.dumps(catalog, ensure_ascii=False, indent=2, separators=(",", " : "))
    text = re.sub(r"(?m)^(\s*)(.* : )\{\}(,?)$", r"\1\2{\n\n\1}\3", text)  # Xcode's style
    with open(PATH, "w", encoding="utf-8") as handle:
        handle.write(text)

    missing = [
        key for key, entry in merged.items()
        if "fr" not in entry.get("localizations", {}) and entry.get("shouldTranslate") is not False
    ]
    print(f"{len(merged)} strings, {len(missing)} without French")
    for key in missing:
        print(f"  {key[:110]}")


if __name__ == "__main__":
    main()
