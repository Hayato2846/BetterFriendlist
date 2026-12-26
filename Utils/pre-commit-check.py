#!/usr/bin/env python3
"""Check the working tree or Git's selected index without modifying either."""

import argparse
from collections import Counter
import hashlib
from io import BytesIO
import json
import re
import subprocess
import sys
from pathlib import Path

if sys.platform == 'win32':
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')

ADDON_ROOT = Path(__file__).resolve().parents[1]
CHANGELOG_MD = Path("CHANGELOG.md")
CHANGELOG_LUA = Path("BetterFriendlist_Settings/Modules/ReleaseNotes.lua")
CHANGELOG_INDEX_LUA = Path("Modules/Changelog.lua")
RELEASE_HEADING = re.compile(r'^## \[([\w.\-]+)\](?:[ \t]*-[ \t]*.+|[ \t]*)$', re.M)
MAX_VERSIONS = 10


def included(path: Path) -> bool:
    # External simulator/source fixtures and libraries are not addon code.
    return path.parts[0] != "reference" and "Libs" not in str(path) and "WoW UI Source" not in str(path)


def staged_files() -> dict[Path, bytes]:
    """Read blobs from Git's own index, including the temporary index of git commit --only."""
    listing = subprocess.check_output(
        ["git", "--no-optional-locks", "ls-files", "--stage", "-z", "--", "*.lua", "CHANGELOG.md"],
        cwd=ADDON_ROOT,
    )
    entries = {}
    for entry in listing.split(b"\0"):
        if not entry:
            continue
        info, name = entry.split(b"\t", 1)
        path = Path(name.decode("utf-8"))
        if not included(path):
            continue
        mode, oid, stage = info.split()
        if stage != b"0" or mode not in (b"100644", b"100755"):
            raise ValueError(f"Unmerged or non-regular index entry: {path}")
        entries[path] = oid

    # A single batch avoids a Git process per file. No checkout or filters are needed.
    data = BytesIO(subprocess.check_output(
        ["git", "cat-file", "--batch"], cwd=ADDON_ROOT,
        input=b"".join(oid + b"\n" for oid in entries.values()),
    ))
    files = {}
    for path, oid in entries.items():
        header = data.readline().split()
        if len(header) != 3 or header[:2] != [oid, b"blob"]:
            raise ValueError(f"Missing staged content: {path}")
        files[path] = data.read(int(header[2]))
        if data.read(1) != b"\n":
            raise ValueError(f"Incomplete staged content: {path}")
    return files


def working_files() -> dict[Path, bytes]:
    paths = [CHANGELOG_MD, *(f.relative_to(ADDON_ROOT) for f in ADDON_ROOT.rglob("*.lua"))]
    return {path: (ADDON_ROOT / path).read_bytes() for path in paths if included(path)}


def generated_changelog(files: dict[Path, bytes]) -> dict[Path, str]:
    def read(path):
        if path not in files:
            raise ValueError(f"Missing changelog input: {path.as_posix()}")
        return files[path].decode("utf-8").replace("\r\n", "\n")

    md, notes, index = read(CHANGELOG_MD), read(CHANGELOG_LUA), read(CHANGELOG_INDEX_LUA)
    changes = {}

    # Preserve the draft and prereleases in addition to the ten stable releases.
    stable = list(re.finditer(r"^## \[\d+\.\d+\.\d+\]", md, re.M))
    if len(stable) > MAX_VERSIONS:
        md = md[:stable[MAX_VERSIONS].start()].rstrip()
        if not md.endswith("\n---"):
            md += "\n\n---"
        md += "\n\n*Older versions archived. Full history available in git.*\n"
        changes[CHANGELOG_MD] = md

    versions = RELEASE_HEADING.findall(md)
    generated_index, count = re.subn(
        r"(?ms)^local RELEASE_VERSIONS = \{\n.*?^\}",
        "local RELEASE_VERSIONS = {\n" + "".join(f'\t"{v}",\n' for v in versions) + "}",
        index,
    )
    if not versions or count != 1:
        raise ValueError(f"Missing release headings or invalid release index in {CHANGELOG_INDEX_LUA.as_posix()}")
    if index != generated_index:
        changes[CHANGELOG_INDEX_LUA] = generated_index

    if "]]" in md:
        raise ValueError("CHANGELOG.md contains the Lua long string terminator ']]'")
    generated_notes, count = re.subn(
        r"(?ms)^local CHANGELOG_TEXT = \[\[.*?^\]\]$",
        lambda _: "local CHANGELOG_TEXT = [[" + md.rstrip("\n") + "\n]]",
        notes,
    )
    if count != 1:
        raise ValueError(f"Invalid CHANGELOG_TEXT in {CHANGELOG_LUA.as_posix()}")
    if notes != generated_notes:
        changes[CHANGELOG_LUA] = generated_notes
    return changes


def sync_changelog():
    paths = (CHANGELOG_MD, CHANGELOG_INDEX_LUA, CHANGELOG_LUA)
    files = {path: (ADDON_ROOT / path).read_bytes() for path in paths}
    changes = generated_changelog(files)
    for path, content in changes.items():
        newline = "\r\n" if b"\r\n" in files[path] else "\n"
        (ADDON_ROOT / path).write_text(content, encoding="utf-8", newline=newline)
        print(f"[SYNCED] {path.as_posix()}")
    print("[OK] Changelog synchronized in the working tree. Review and stage the intended changes.")


def warning_report(warnings, files):
    """Keep the location for humans. Match the rule, file, source context and occurrence."""
    seen = Counter()
    rows = []
    current = None
    for path, rule, number, detail in sorted(warnings):
        if path != current:
            current = path
            lines = files[path].decode("utf-8", errors="ignore").split("\n")
            # Use named top-level Lua functions as anchors where available.
            scope = ""
            scopes = {}
            for i, line in enumerate(lines, 1):
                fn = re.match(r"^(?:local\s+)?function\s+([\w.:]+)\s*\(", line)
                if fn:
                    scope = fn[1]
                elif re.match(r"^end\b", line):
                    scope = ""
                scopes[i] = scope
        code = lines[number - 1].strip()
        # A multiline print opener alone cannot identify its arguments.
        if rule == "DEBUG-PRINT" and code.endswith("("):
            for line in lines[number:number + 30]:
                part = line.strip()
                if part and not part.startswith("--"):
                    code += "\n" + part
                if part == ")":
                    break
        context = "\n".join((scopes[number], code, detail if rule == "CLASSIC-GUARD" else ""))
        digest = hashlib.sha256(context.encode("utf-8")).hexdigest()
        key = f"{rule}|{path.as_posix()}|{digest}"
        seen[key] += 1
        rows.append({"Type": rule, "Path": path.as_posix(), "Line": number, "Signature": f"{key}|{seen[key]}"})
    return {"schemaVersion": 2, "warningCount": len(rows), "warnings": rows}


class BugChecker:
    def __init__(self):
        self.errors = []
        self.warnings = []
    
    def check_or_true_pattern(self, filepath: Path, content: str):
        """Lua 'or true' precedence bug detection"""
        pattern = r'(\w+\.?\w*)\s+or\s+true'
        for i, line in enumerate(content.split('\n'), 1):
            if re.search(pattern, line) and 'FIX' not in line.upper():
                self.errors.append(
                    f"[OR-TRUE BUG] {filepath.as_posix()}:{i}\n"
                    f"  -> {line.strip()}\n"
                    f"  Fix: Use 'if X == nil then X = true end' pattern"
                )
    
    def check_classic_guards(self, filepath: Path, content: str):
        """Check for missing Classic API guards"""
        retail_apis = ['C_Texture', 'Enum.TitleIconVersion', 'C_MythicPlus']
        for api in retail_apis:
            if api in content:
                # Check if guarded
                guard_pattern = rf'if\s+{api.split(".")[0]}\s+and'
                if not re.search(guard_pattern, content):
                    for i, line in enumerate(content.split('\n'), 1):
                        if api in line:
                            self.warnings.append((filepath, "CLASSIC-GUARD", i, f"{api} used without Classic guard"))
                            break
    
    def check_timer_cleanup(self, filepath: Path, content: str):
        """Check for timers without stored references"""
        for i, line in enumerate(content.split('\n'), 1):
            # Find C_Timer.NewTicker or NewTimer that aren't assigned to self.X
            if 'C_Timer.NewTicker(' in line or 'C_Timer.NewTimer(' in line:
                # Check if it's assigned to a variable (self.X = or local X =)
                if not re.search(r'(self\.\w+|local\s+\w+)\s*=\s*C_Timer', line):
                    self.warnings.append((filepath, "TIMER-CLEANUP", i,
                                          f"Timer created without reference storage\n  -> {line.strip()}"))

    def check_debug_prints(self, filepath: Path, content: str):
        """Warn on print() or DebugPrint() usage"""
        for i, line in enumerate(content.split('\n'), 1):
            stripped = line.strip()
            if stripped.startswith('--'):
                continue
            if re.search(r'\bprint\s*\(', line) or re.search(r'\bDebugPrint\s*\(', line) or 'BFL:DebugPrint(' in line:
                self.warnings.append((filepath, "DEBUG-PRINT", i,
                                      f"Debug output detected (print/DebugPrint)\n  -> {stripped}"))
    
    def check_locale_completeness(self, files):
        expected = {"enUS", "deDE", "esES", "esMX", "frFR", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW"}
        found = {f.stem for f in files if f.parent == Path("Locales")}
        if expected - found:
            self.errors.append(f"[LOCALE-MISSING] Missing locale files: {sorted(expected - found)}")

    def run_all_checks(self, files, as_json=False):
        for lua_file, raw in files.items():
            if lua_file.suffix.lower() != ".lua":
                continue
            content = raw.decode("utf-8", errors="ignore").replace("\r\n", "\n")
            self.check_or_true_pattern(lua_file, content)
            self.check_classic_guards(lua_file, content)
            self.check_timer_cleanup(lua_file, content)
            self.check_debug_prints(lua_file, content)

        self.check_locale_completeness(files)

        # Output results
        if self.errors:
            print("[ERROR] ERRORS (must fix):\n")
            for e in self.errors:
                print(f"  {e}\n")
        
        if as_json:
            if self.errors:
                return 1
            print(json.dumps(warning_report(self.warnings, files)))
            return 0

        if self.warnings:
            print("[WARN] WARNINGS (review):\n")
            for path, rule, number, detail in self.warnings:
                print(f"  [{rule}] {path.as_posix()}:{number}\n  -> {detail}\n")
        
        if not self.errors and not self.warnings:
            print("[OK] All checks passed!")
            return 0
        
        return 1 if self.errors else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--staged", action="store_true", help="check the selected Git index")
    mode.add_argument("--warnings-json", action="store_true", help="emit structured warnings on success")
    mode.add_argument("--sync-changelog", action="store_true",
                      help="trim history and synchronize both Lua files in the working tree without staging")
    args = parser.parse_args()
    try:
        if args.sync_changelog:
            sync_changelog()
            return 0
        files = staged_files() if args.staged else working_files()
        scope = "selected index" if args.staged else "working tree"
        if not args.warnings_json:
            print(f"[CHECK] BetterFriendlist pre-commit validation ({scope})")
        changes = generated_changelog(files)
        if changes:
            stale = ", ".join(path.as_posix() for path in changes)
            print(f"[ERROR] Stale changelog in {scope}: {stale}. "
                  "Run python Utils/pre-commit-check.py --sync-changelog, then review and stage matching changes.")
            return 1
        if not args.warnings_json:
            print("[OK] Changelog is synchronized.")
        return BugChecker().run_all_checks(files, args.warnings_json)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"[ERROR] {error}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
