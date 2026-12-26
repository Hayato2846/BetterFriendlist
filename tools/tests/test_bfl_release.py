"""Check review and release boundaries using private Git repositories and local ZIPs."""

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
import zipfile


TOOLS = Path(__file__).resolve().parents[1]
VERSION = "3.3.0-beta1"
MAIN = "BetterFriendlist.toc"
SETTINGS = "BetterFriendlist_Settings/BetterFriendlist_Settings.toc"
DEV = "BetterFriendlist_DevTools/BetterFriendlist_DevTools.toc"
BRIDGE = "!BetterFriendlist_MenuBridge/!BetterFriendlist_MenuBridge.toc"


class Fixture(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="BFL release ", dir=os.environ.get("BFL_TEST_TEMP"))
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.repo = self.root / "source"
        self.repo.mkdir()
        self.env = {k: v for k, v in os.environ.items()
                    if not k.startswith(("GIT_", "GITHUB_", "BFL_"))}
        self.env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull, GIT_ALLOW_PROTOCOL="file",
                        GIT_AUTHOR_NAME="Fixture", GIT_COMMITTER_NAME="Fixture",
                        GIT_AUTHOR_EMAIL="test@example.invalid", GIT_COMMITTER_EMAIL="test@example.invalid",
                        BFL_LUA=os.getenv("BFL_LUA", "lua"), NO_COLOR="1")
        self.git("init", "--initial-branch=main")
        self.write(MAIN, f"## Version: {VERSION}\n")
        for script in ("LocalizationCheck", "ReadyForQA", "SmokeCheck"):
            self.write(f"tools/BFL-{script}.ps1", "exit 0\n")
        self.write("tools/BFL-LocalizationRuntimeSmoke.lua", "return 1\n")

    def write(self, name, text):
        path = self.repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8", newline="")

    def git(self, *args):
        return subprocess.check_output(["git", *args], env=self.env, cwd=self.repo, text=True,
                                       encoding="utf-8", timeout=30).strip()

    def commit(self):
        self.git("add", ".")
        self.git("commit", "-m", "fixture")
        return self.git("rev-parse", "HEAD")

    def tool(self, name, *args, fail=False):
        result = subprocess.run(["pwsh", "-NoProfile", "-File", str(TOOLS / f"BFL-{name}.ps1"), *args],
                                env=self.env, cwd=self.repo, text=True, encoding="utf-8",
                                capture_output=True, timeout=60)
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, int(fail), output)
        return output


class ClientSelection(Fixture):
    def test_writes_require_explicit_client(self):
        hub = self.root / "isolated hub"
        wow = self.root / "isolated wow"
        for name, args in (("Deploy", []), ("InstallRelease", ["-Zip", str(self.root / "test.zip")])):
            with self.subTest(tool=name):
                result = self.tool(name, *args, "-Root", str(hub), "-WowRoot", str(wow), fail=True)
                self.assertIn("Explicit -Client", result)
                self.assertFalse(hub.exists() or wow.exists())


class Review(Fixture):
    def test_committed_staged_unstaged_untracked_and_deleted_paths(self):
        for name in ("unstaged", "deleted"):
            self.write(f"Settings/{name}.lua", "return 1\n")
        base = self.commit()
        self.write("Settings/committed.lua", "print(1)\n")
        self.commit()
        self.write("Settings/staged.lua", "print(2)\n")
        self.git("add", "Settings/staged.lua")
        self.write("Settings/unstaged.lua", "print(3)\n")
        self.write("Settings/untracked.lua", "print(4)\n")
        (self.repo / "Settings/deleted.lua").unlink()
        report = self.tool("ReviewCheck", "-SkipPackageCheck", "-BaseRef", base, fail=True)
        self.assertCountEqual(re.findall(r"^  - Settings/(.*)\.lua$", report, re.M),
                              ["committed", "staged", "unstaged", "untracked", "deleted"])
        self.assertCountEqual(re.findall(r"\[FAIL\] Settings/(.*)\.lua:1 ", report),
                              ["committed", "staged", "unstaged", "untracked"])

    def test_partially_staged_rename_uses_current_line_numbers(self):
        before = "-- unchanged heading\nprint('legacy')\n" + "-- original text\n" * 10
        self.write("old.lua", before)
        base = self.commit()
        committed = before + "print('committed')\n"
        self.write("old.lua", committed)
        self.commit()
        name = "Settings/Neu [1].lua"
        (self.repo / "Settings").mkdir()
        self.git("mv", "old.lua", name)
        staged = "-- first\n" + committed + "print('staged')\n"
        self.write(name, staged)
        self.git("add", name)
        self.write(name, "-- second\n" + staged + "print('current')\n")
        report = self.tool("ReviewCheck", "-SkipPackageCheck", "-BaseRef", base, fail=True)
        self.assertEqual(report.count(f"  - {name}"), 1)
        self.assertEqual(re.findall(r"\[FAIL\].*\.lua:(\d+) ", report), ["15", "16", "17"])

    def test_invalid_base_fails_closed(self):
        self.commit()
        report = self.tool("ReviewCheck", "-SkipPackageCheck", "-BaseRef", "absent", fail=True)
        self.assertIn("absent", report)

    def test_unstaged_revert_or_deletion_does_not_hide_staged_violations(self):
        for name in ("restored.lua", "removed.lua"):
            self.write(name, "print('legacy')\nreturn 1\n")
        base = self.commit()
        for name in ("restored.lua", "removed.lua"):
            self.write(name, "print('legacy')\nprint('staged')\n")
        self.git("add", ".")
        self.write("restored.lua", "print('legacy')\nreturn 1\n")
        (self.repo / "removed.lua").unlink()
        report = self.tool("ReviewCheck", "-SkipPackageCheck", "-BaseRef", base, fail=True)
        self.assertCountEqual(re.findall(r"\[FAIL\] index (.*\.lua:\d+) ", report),
                              ["restored.lua:2", "removed.lua:2"])


class SourceFixture(Fixture):
    def setUp(self):
        super().setUp()
        self.write("CHANGELOG.md", f"## [{VERSION}] - 2026-01-01\n")
        pkgmeta = (TOOLS.parent / ".pkgmeta").read_text(encoding="utf-8")
        self.write(".pkgmeta", re.sub(r"^release-type:.*$", "release-type: beta", pkgmeta, flags=re.M))
        self.write("Utils/pre-commit-check.py", "raise SystemExit(0)\n")
        self.paths = [MAIN, BRIDGE] + [path.relative_to(TOOLS.parent).as_posix()
                                      for path in TOOLS.parent.glob("BetterFriendlist_*/BetterFriendlist_*.toc")]
        self.assertEqual(len(self.paths), 12)
        for name in self.paths:
            self.write(name, f"\ufeff## Version: {VERSION}  \r\n")


class Metadata(SourceFixture):
    def test_promoted_channels_require_exact_release_suffixes(self):
        for suffix, channel in (("-beta.2", "beta"), ("-Beta2", "beta"), ("-rc-beta2", "beta"),
                                ("-alpha2", "beta"), ("", "beta")):
            version = "3.3.0" + suffix
            self.write("CHANGELOG.md", f"## [{version}] - 2026-01-01\n")
            pkgmeta = (self.repo / ".pkgmeta").read_text()
            self.write(".pkgmeta", re.sub(r"^release-type:.*$", f"release-type: {channel}", pkgmeta, flags=re.M))
            for name in self.paths:
                self.write(name, f"## Version: {version}\n")
            self.assertIn("release-type", self.tool("PackageCheck", fail=True))
    def test_package_rejects_mismatched_settings_before_other_metadata(self):
        self.write(SETTINGS, "## Version: 9.9.9\n")
        output = self.tool("PackageCheck", fail=True)
        for detail in ("BetterFriendlist_Settings.toc", VERSION, "9.9.9"):
            self.assertIn(detail, output)

    def test_every_source_toc_requires_exactly_one_matching_version(self):
        # Keep the entire negative matrix in one PowerShell process.
        script = self.root / "check.ps1"
        script.write_text(r"""
param($Helper, $Version, $Paths)
$ErrorActionPreference = 'Stop'
. $Helper
$repo = (Get-Location).Path
Assert-BFLSourceMetadata -Root $repo -Version $Version
foreach ($file in $Paths.Split(',')) {
    $valid = "## Version: $Version"
    foreach ($invalid in @('', '## Version: 9.9.9', ("$valid" + [Environment]::NewLine + $valid), $null)) {
        if ($null -eq $invalid) { Remove-Item -LiteralPath $file }
        else { Set-Content -LiteralPath $file -Value $invalid }
        try {
            Assert-BFLSourceMetadata -Root $repo -Version $Version
            throw 'Invalid version accepted'
        } catch {
            $message = $_.Exception.Message
            if (-not ($message.Contains($file) -and $message.Contains($Version) -and $message.Contains('found'))) {
                throw "Wrong diagnostic for $file ($invalid) - $message"
            }
        } finally { Set-Content -LiteralPath $file -Value $valid }
    }
}
Set-Content CHANGELOG.md '## [DRAFT]'
Set-Content .pkgmeta 'release-type: release'
Assert-BFLSourceMetadata -Root $repo
""", encoding="utf-8")
        subprocess.run(["pwsh", "-NoProfile", "-File", script, TOOLS / "BFL-ReleaseMetadata.ps1",
                        VERSION, ",".join(self.paths)], env=self.env, cwd=self.repo, check=True, timeout=30)

    def archive(self, version=VERSION, paths=None, fail=False, pin=None, rename=None):
        path = self.root / "release.zip"
        if paths is None:
            paths = [name for name in self.paths if name != DEV]
        with zipfile.ZipFile(path, "w") as archive:
            for name in paths:
                data = (self.repo / name).read_bytes().replace(VERSION.encode(), version.encode())
                target = "BetterFriendlist/" + MAIN if name == MAIN else name
                archive.writestr((rename or {}).get(name, target), data)
        return self.tool("InstallRelease", "-Zip", path, "-ValidateOnly", "-Version", pin or version,
                         "-Root", self.root, "-WowRoot", self.root / "fake-wow", fail=fail)

    def test_validate_only_accepts_current_and_historical_archives(self):
        self.archive()
        self.archive("3.2.9", [MAIN, BRIDGE])
        self.archive("2.6.0", [MAIN])
        self.assertFalse((self.root / "deploy").exists())

    def test_current_zip_rejects_incomplete_qa_and_unapproved_versions(self):
        shipped = [p for p in self.paths if p != DEV]
        self.assertIn("BetterFriendlist_Settings.toc", self.archive(paths=[p for p in shipped if p != SETTINGS], fail=True))
        self.assertIn("DevTools", self.archive(paths=self.paths, fail=True))
        self.assertIn("3.3.0-beta2", self.archive(pin="3.3.0-beta2", fail=True))
        self.write(BRIDGE, "## Version: 9.9.9\n")
        self.assertIn("9.9.9", self.archive(fail=True))

    def test_companions_must_be_siblings_in_modern_archives(self):
        for invalid in ("BetterFriendlist/" + SETTINGS, SETTINGS.replace("Settings/", "settings/")):
            self.assertIn("Settings.toc", self.archive(rename={SETTINGS: invalid}, fail=True))


class TagGate(SourceFixture):
    tag = "refs/tags/v" + VERSION

    def setUp(self):
        super().setUp()
        self.previous = self.commit()
        self.git("update-ref", "refs/tags/v3.2.9", self.previous)
        self.write("feature.lua", "return 1\n")
        self.candidate = self.commit()
        self.remote = str(self.root / "private.git")
        self.git("clone", "--bare", "--quiet", str(self.repo), self.remote)
        candidate = self.root / "candidate"
        self.git("clone", "--quiet", self.remote, str(candidate))
        self.repo = candidate

    def gate(self, *args, fail=False):
        return self.tool("CreateReleaseTag", "-Version", VERSION, *args, fail=fail)

    def publish(self, *args, fail=False):
        return self.gate("-Push", "-CandidateCommit", self.candidate, *args, fail=fail)

    def test_inconsistent_metadata_stops_validation(self):
        self.write(SETTINGS, "## Version: 9.9.9\n")
        self.commit()
        self.assertIn("9.9.9", self.gate("-ValidateOnly", fail=True))
        self.write(SETTINGS, f"## Version: {VERSION}\n")
        self.write(".pkgmeta", "release-type: release\n")
        self.commit()
        self.assertIn("release-type", self.gate("-ValidateOnly", fail=True))

    def test_wrong_commit_blocks_before_tag_creation(self):
        self.assertIn("CandidateCommit", self.gate("-Push", fail=True))
        self.assertIn("HEAD", self.gate("-Push", "-CandidateCommit", self.previous, fail=True))
        self.git("switch", "--quiet", "-c", "candidate")
        self.git("update-ref", "refs/heads/main", self.previous)
        self.assertIn("main", self.publish(fail=True))
        self.git("update-ref", "refs/heads/main", self.candidate)
        self.git("--git-dir=" + self.remote, "update-ref", "refs/heads/main", self.previous)
        self.assertIn("origin/main", self.publish(fail=True))
        self.assertFalse(self.git("tag", "--list", "v" + VERSION))

    def test_local_only_resume_requires_unchanged_annotated_tag_and_no_remote(self):
        self.gate()
        tag_object = self.git("rev-parse", self.tag)
        self.assertNotEqual(tag_object, self.candidate)
        self.publish(fail=True)
        self.publish("-ResumeLocalTag", self.candidate, fail=True)
        self.publish("-ResumeLocalTag", tag_object, "-ReplaceTagObject", tag_object, fail=True)
        self.assertFalse(self.git("ls-remote", "--refs", "origin", self.tag))
        self.publish("-ResumeLocalTag", tag_object)
        self.assertEqual(self.git("rev-parse", self.tag), tag_object)
        self.assertEqual(self.git("ls-remote", "--refs", "origin", self.tag), f"{tag_object}\t{self.tag}")
        self.publish("-ResumeLocalTag", tag_object, fail=True)

    def test_validation_failure_prevents_resume(self):
        self.write("tools/BFL-ReadyForQA.ps1", "if ($env:BREAK_QA) { exit 7 }\nexit 0\n")
        self.candidate = self.commit()
        self.git("push", "--quiet", "origin", "refs/heads/main:refs/heads/main")
        self.gate()
        obj = self.git("rev-parse", self.tag)
        self.env["BREAK_QA"] = "1"
        self.assertIn("exit code 7", self.publish("-ResumeLocalTag", obj, fail=True))
        self.assertEqual(self.git("rev-parse", self.tag), obj)
        self.assertFalse(self.git("ls-remote", "--refs", "origin", self.tag))

    def test_publish_and_explicit_replacement(self):
        self.publish()
        first = self.git("rev-parse", self.tag)
        self.write("feature.lua", "return 2\n")
        self.candidate = self.commit()
        self.git("push", "--quiet", "origin", "refs/heads/main:refs/heads/main")
        self.publish("-ResumeLocalTag", first, fail=True)
        self.publish("-ReplaceTagObject", first)
        self.assertEqual(self.git("--git-dir=" + self.remote, "rev-parse", self.tag + "^{commit}"), self.candidate)

    def test_resume_replacement_requires_exact_prior_remote_object(self):
        self.publish()
        old = self.git("rev-parse", self.tag)
        self.write("feature.lua", "return 2\n")
        self.candidate = self.commit()
        self.git("push", "--quiet", "origin", "refs/heads/main:refs/heads/main")
        self.gate("-ReplaceTagObject", old)
        new = self.git("rev-parse", self.tag)
        self.publish("-ResumeLocalTag", new, fail=True)
        self.publish("-ResumeLocalTag", new, "-ReplaceTagObject", self.previous, fail=True)
        self.assertEqual(self.git("--git-dir=" + self.remote, "rev-parse", self.tag), old)
        self.publish("-ResumeLocalTag", new, "-ReplaceTagObject", old)
        self.assertEqual(self.git("rev-parse", self.tag), new)
        self.assertEqual(self.git("--git-dir=" + self.remote, "rev-parse", self.tag), new)


class ReleaseEvidence(SourceFixture):
    def setUp(self):
        super().setUp()
        self.env["PYTHONDONTWRITEBYTECODE"] = "1"
        self.write("tools/BFL-LocalizationCheck.ps1", """
param($Mode, $BaseRef)
Add-Content -LiteralPath ../executed.txt -Value $Mode
if ($Mode -eq 'Changed' -and $env:FAIL_FRESHNESS) { exit 9 }
exit 0
""")
        self.write("tools/BFL-LocalizationRuntimeSmoke.lua", """
assert(arg[1])
local file = assert(io.open("../executed.txt", "a"))
file:write("runtime\\n")
file:close()
if os.getenv("FAIL_RUNTIME") then os.exit(6) end
""")
        self.write("tools/BFL-ReadyForQA.ps1", """
param($BaseRef, [switch]$SkipBranchTriage, [hashtable]$ReleaseEvidence)
if ($env:OMIT_REVIEW) { exit 0 }
& "$PSScriptRoot/BFL-ReviewCheck.ps1" -BaseRef $BaseRef -SkipPackageCheck -SmokeMode Full -ReleaseEvidence $ReleaseEvidence
exit $LASTEXITCODE
""")
        for name in ("BFL-ReviewCheck.ps1", "BFL-SmokeCheck.ps1", "bfl_smoke.py", "bfl_wow_source.py",
                     "BFL-LocalizationAllowlist.json"):
            shutil.copyfile(TOOLS / name, self.repo / "tools" / name)
        manifest = json.loads((TOOLS / "BFL-SmokeTests.json").read_text(encoding="utf-8-sig"))
        manifest["tests"] = [{"file": "BFL-LocalizationRuntimeSmoke.lua", "arguments": ["{repo}"]}]
        self.write("tools/BFL-SmokeTests.json", json.dumps(manifest))
        self.write("Locales/enUS.lua", "return 1\n")
        self.git("update-ref", "refs/tags/v3.2.9", self.commit())
        self.write("feature.lua", "return 1\n")
        self.commit()

    def test_release_checks_run_once_and_missing_evidence_runs_direct_checks(self):
        # A second executable name can occur on Ubuntu via /usr/bin and /bin.
        # Put a nonfunctional copy last so both gate paths must use the first.
        alternate = self.root / "later-on-path"
        alternate.mkdir()
        binary = Path(shutil.which(self.env["BFL_LUA"])).name
        shadow = alternate / binary
        shadow.write_bytes(b"#!/bin/sh\nexit 88\n")
        shadow.chmod(0o755)
        self.env["PATH"] = self.env["PATH"] + os.pathsep + str(alternate)
        for omit in ("", "yes"):
            self.env["OMIT_REVIEW"] = omit
            self.tool("CreateReleaseTag", "-Version", VERSION, "-ValidateOnly")
            executed = self.root / "executed.txt"
            self.assertCountEqual(executed.read_text().splitlines(), ["Full", "Changed", "runtime"])
            executed.unlink()

    def test_old_report_cannot_replace_missing_checks(self):
        stale = self.root / "stale.json"
        stale.write_text('{"mode":"Full","results":[{"file":"BFL-LocalizationRuntimeSmoke.lua","status":"PASS"}]}')
        self.env.update(OMIT_REVIEW="yes", BFL_SMOKE_REPORT=str(stale))
        for fail in ("FAIL_RUNTIME", "FAIL_FRESHNESS"):
            self.env[fail] = "yes"
            self.tool("CreateReleaseTag", "-Version", VERSION, fail=True)
            self.assertFalse(self.git("tag", "--list", "v" + VERSION))
            del self.env[fail]
