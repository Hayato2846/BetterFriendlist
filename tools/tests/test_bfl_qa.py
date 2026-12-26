"""Verify focused selection and caching with private Git, Lua and WoW source fixtures."""

import json
import os
from pathlib import Path, PurePosixPath, PureWindowsPath
import shutil
import subprocess
import sys
import tempfile
import unittest


TOOLS = Path(__file__).resolve().parents[1]
LUA = os.environ.get("BFL_LUA", "lua")
sys.path.insert(0, str(TOOLS))
import bfl_qa


class LuaExecutableTests(unittest.TestCase):
    def test_linux_ci_binary_and_launcher_extensions(self):
        self.assertTrue(bfl_qa.supports_lua_fingerprint(PurePosixPath("/usr/bin/lua5.4")))
        self.assertTrue(bfl_qa.supports_lua_fingerprint(PurePosixPath("/usr/bin/lua")))
        self.assertTrue(bfl_qa.supports_lua_fingerprint(PureWindowsPath("C:/Lua/lua.exe")))
        for launcher in ("lua5.4.sh", "run.4", "lua.cmd", "lua.bat"):
            self.assertFalse(bfl_qa.supports_lua_fingerprint(PurePosixPath(launcher)))
        self.assertFalse(bfl_qa.supports_lua_fingerprint(PureWindowsPath("C:/Lua/lua5.4")))


class FocusedTests(unittest.TestCase):
    def setUp(self):
        for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY"):
            self.assertFalse(os.getenv(key), f"Clear {key} before running isolated Git tests")
        private = tempfile.TemporaryDirectory(prefix="bfl-focused-", dir=os.environ.get("BFL_TEST_TEMP"))
        self.addCleanup(private.cleanup)
        self.root = Path(private.name)
        self.repo = self.root / "addon"
        self.tools = self.repo / "tools"
        self.tools.mkdir(parents=True)
        self.hub = self.root / "hub"
        self.reference_root = self.root / "references"
        self.live = self.reference_root / "wow-ui-source-live"
        self.native = self.live / "Interface/AddOns/Blizzard_Test/Fixture.lua"
        self.native.parent.mkdir(parents=True)
        self.native.write_text("return true\n", encoding="utf-8")
        (self.live / "version.txt").write_text("1.2.3.45678\n", encoding="utf-8")
        self.commit_fixture(self.live)

        modules = self.repo / "Modules"
        modules.mkdir()
        self.input = modules / "Widget.lua"
        self.input.write_text("return 1\n", encoding="utf-8")
        self.test_file = self.tools / "BFL-WidgetSmoke.lua"
        self.test_file.write_text(
            'assert(dofile("Modules/Widget.lua") > 0)\n'
            'assert(dofile(arg[2] .. "/Interface/AddOns/Blizzard_Test/Fixture.lua"))\n',
            encoding="utf-8",
        )
        (self.tools / "BFL-OtherSmoke.lua").write_text("error('unrelated fixture')\n", encoding="utf-8")
        manifest = {
            "schemaVersion": 1,
            "sources": {name: {"revision": "0" * 40, "repository": "unused", "version": "1.2.3.45678"}
                        for name in ("live", "forever", "classic")},
            "tests": [
                {"file": self.test_file.name, "arguments": ["{repo}", "{live}"]},
                {"file": "BFL-OtherSmoke.lua", "arguments": ["{repo}"]},
            ],
        }
        (self.tools / "BFL-SmokeTests.json").write_text(json.dumps(manifest), encoding="utf-8")
        shutil.copyfile(TOOLS / "bfl_smoke.py", self.tools / "bfl_smoke.py")
        shutil.copyfile(TOOLS / "bfl_wow_source.py", self.tools / "bfl_wow_source.py")
        self.commit_fixture(self.repo)
        self.input.write_text("return 2\n", encoding="utf-8")

    def git(self, repo, *command):
        subprocess.run(["git", "-C", str(repo), *command], capture_output=True, check=True, timeout=15)

    def commit_fixture(self, repo):
        self.git(repo, "init", "-b", "main")
        self.git(repo, "add", ".")
        self.git(repo, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-m", "Fixture")

    def invoke(self, *args, exit_code=0, **overrides):
        env = {key: value for key, value in os.environ.items()
               if not key.startswith(("LUA_INIT", "LUA_PATH", "LUA_CPATH", "PYTHON"))
               and key != "GITHUB_STEP_SUMMARY"}
        env.update(overrides)
        result = subprocess.run(
            [sys.executable, "-B", str(TOOLS / "bfl_qa.py"), "--repo", str(self.repo),
             "--root", str(self.hub), "--reference-root", str(self.reference_root), "--lua", LUA, "--json", *args],
            env=env, capture_output=True, encoding="utf-8", timeout=20, check=False,
        )
        self.assertEqual(result.returncode, exit_code, result.stdout + result.stderr)
        return json.loads(result.stdout)

    def test_checkout_override_cannot_hide_worktree_changes(self):
        report = self.invoke("--list", exit_code=2, GIT_INDEX_FILE=str(self.root / "other-index"))
        self.assertIn("GIT_INDEX_FILE", report["error"])

    def test_list_reads_staged_and_committed_changes_without_writes(self):
        self.git(self.repo, "switch", "-c", "feature")
        self.git(self.repo, "add", "Modules/Widget.lua")
        self.assertEqual(self.invoke("--list")["tests"], [self.test_file.name])
        self.git(self.repo, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-m", "Edit")
        report = self.invoke("--list")
        self.assertEqual((report["scope"], report["status"]), ("focused", "listed"))
        self.assertEqual(report["tests"], [self.test_file.name])
        self.assertFalse(self.hub.exists())

    def test_changelog_selects_its_consumer(self):
        self.test_file.write_text('assert(io.open("CHANGELOG.md"))\n', encoding="utf-8")
        (self.repo / "CHANGELOG.md").write_text("Notes\n", encoding="utf-8")
        report = self.invoke("--list")
        self.assertEqual(report["matched"]["CHANGELOG.md"], [self.test_file.name])

    def test_selects_both_relative_and_root_joined_consumers(self):
        other = self.tools / "BFL-OtherSmoke.lua"
        other.write_text('assert(dofile(root .. "/Modules/Widget.lua"))\n')
        self.git(self.repo, "add", "tools")
        self.git(self.repo, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-m", "Register consumer")
        report = self.invoke("--list")
        self.assertEqual(report["matched"]["Modules/Widget.lua"], [self.test_file.name, other.name])

    def test_unknown_file_or_base_uses_full_inventory(self):
        (self.repo / "unexpected.xml").write_text("<Ui/>", encoding="utf-8")
        unknown = self.invoke("--list")
        self.assertEqual(unknown["scope"], "full")
        self.assertEqual(unknown["unmapped"], ["unexpected.xml"])
        self.assertEqual(len(unknown["tests"]), 2)
        self.assertIsNone(self.invoke("--base-ref", "does-not-exist", "--list")["mergeBase"])

    def prepare_version_change(self):
        with self.test_file.open("a") as script:
            script.write("local api = BFL.TOCVersion\n")
        manifests = [self.repo / "BetterFriendlist.toc"]
        for addon in ("!BetterFriendlist_MenuBridge", "BetterFriendlist_Settings"):
            directory = self.repo / addon
            directory.mkdir()
            manifests.append(directory / (addon + ".toc"))
        for path in manifests:
            path.write_bytes(b"## Interface: 120107\n## Version: 3.2.7\nCore.lua\n")
        (self.repo / "CHANGELOG.md").write_text("## [3.2.7]\n", encoding="utf-8")
        (self.tools / "BFL-OtherSmoke.lua").write_text('assert(io.open("BetterFriendlist.toc"))\n')
        self.git(self.repo, "add", ".")
        self.git(self.repo, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-m", "Register manifests")
        for path in manifests:
            path.write_bytes(b"## Interface: 120107\r\n## Version: 3.3.0\r\nCore.lua\r\n")
        return manifests

    def test_version_bump_keeps_manifest_and_runtime_consumers(self):
        manifests = self.prepare_version_change()
        self.git(self.repo, "switch", "-c", "development")
        for field in ("unstaged", "staged", "committed"):
            with self.subTest(field=field):
                if field == "staged":
                    self.git(self.repo, "add", ".")
                if field == "committed":
                    self.git(self.repo, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                             "commit", "-m", "Version")
                report = self.invoke("--list")
                self.assertEqual(report["scope"], "focused")
                self.assertEqual(report["tests"], ["BFL-OtherSmoke.lua"])
                self.assertEqual(len(report["matched"]), len(manifests))
        self.input.write_text("return 3\n")
        self.assertIn(self.test_file.name, self.invoke("--list")["tests"])

    def test_noncanonical_toc_version_requires_full_inventory(self):
        for manifest in self.prepare_version_change():
            manifest.write_bytes(manifest.read_bytes().replace(b"3.3.0", b"v3.3.0"))
        self.assertEqual(self.invoke("--list")["scope"], "full")

    def test_uncertain_toc_changes_require_full_inventory(self):
        manifest = self.prepare_version_change()[-1]
        original = manifest.read_bytes()
        for candidate in (original.replace(b"3.3.0", b"3.2.7"), original.replace(b"3.3.0", b"3.3.1"),
                          original.replace(b"120107", b"120108"), original + b"More.lua\n",
                          original + b"## Version: 3.3.0\n", original + b"## Dependencies: Other\n"):
            with self.subTest(candidate=candidate):
                manifest.write_bytes(candidate)
                self.assertEqual(self.invoke("--list")["scope"], "full")
        self.git(self.repo, "add", ".")
        manifest.write_bytes(original)
        self.assertEqual(self.invoke("--list")["scope"], "full")
        manifest.unlink()
        self.assertEqual(self.invoke("--list")["scope"], "full")

    @unittest.skipUnless(shutil.which(LUA), "Lua 5.4 is required for cache integration testing")
    def test_failed_forced_run_invalidates_previous_pass(self):
        flag = self.root / "fail"
        with self.test_file.open("a", encoding="utf-8") as script:
            script.write('assert(not io.open("../fail"))\n')
        self.assertIn("receipt", self.invoke())
        flag.touch()
        self.assertEqual(self.invoke("--no-reuse", exit_code=1)["status"], "failed")
        self.assertEqual(self.invoke(exit_code=1)["status"], "failed")

    @unittest.skipUnless(shutil.which(LUA), "Lua 5.4 is required for cache integration testing")
    def test_reuse_requires_exact_successful_inputs_including_dirty_wow_source(self):
        first = self.invoke()
        self.assertEqual(first["status"], "passed")
        self.assertIn("receipt", first, first)
        self.assertEqual(self.invoke()["status"], "reused")
        self.assertEqual(self.invoke("--no-reuse")["status"], "passed")
        self.native.write_text("return true -- dirty source\n", encoding="utf-8")
        second = self.invoke()
        self.assertEqual(second["status"], "passed")
        self.assertNotEqual(first["receipt"]["fingerprint"], second["receipt"]["fingerprint"])
        self.native.write_text("return false\n", encoding="utf-8")
        self.assertEqual(self.invoke(exit_code=1)["status"], "failed")
        self.assertEqual(self.invoke(exit_code=1)["status"], "failed")
        self.assertEqual(len(list((self.hub / "workflow/focused-tests").glob("*.json"))), 2)


if __name__ == "__main__":
    unittest.main()
