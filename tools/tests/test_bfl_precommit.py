"""Check index isolation and hook installation in disposable local repositories."""

import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2]
CHECKER = "Utils/pre-commit-check.py"
INSTALLER = "tools/BFL-GitHooks.ps1"
HOOK = "tools/hooks/pre-commit"
LOG = "CHANGELOG.md"
NOTES = "BetterFriendlist_Settings/Modules/ReleaseNotes.lua"
INDEX = "Modules/Changelog.lua"


class PreCommit(unittest.TestCase):
    def setUp(self):
        self.env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        self.env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
        tmp = tempfile.TemporaryDirectory(prefix="BFL check ", dir=os.environ.get("BFL_TEST_TEMP"))
        self.addCleanup(tmp.cleanup)
        self.repo = Path(tmp.name).resolve() / "source repo"
        self.repo.mkdir()
        self.git("init", "--initial-branch=main")
        self.git("config", "user.name", "Local Test")
        self.git("config", "user.email", "test@example.invalid")
        self.git("config", "core.autocrlf", "false")
        self.write(CHECKER, (SOURCE / CHECKER).read_text(encoding="utf-8"))
        for locale in "enUS deDE esES esMX frFR itIT ptBR ruRU koKR zhCN zhTW".split():
            self.write(f"Locales/{locale}.lua", "")
        self.write("Module.lua", "local value = false\n")
        self.write(LOG, "## [1.0.0]\n\nFirst\n")
        self.write(NOTES, "local CHANGELOG_TEXT = [[## [1.0.0]\n\nFirst\n]]\n\nlocal function F() end\n")
        self.write(INDEX, 'local RELEASE_VERSIONS = {\n\t"1.0.0",\n}\n')
        self.git("add", ".")
        self.git("commit", "-m", "fixture")

    def write(self, name, data, repo=None):
        path = (repo or self.repo) / name
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_bytes(data.encode("utf-8"))

    def command(self, *args, repo=None, fail=False):
        run = subprocess.run(args, cwd=repo or self.repo, env=self.env, stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, encoding="utf-8", timeout=40)
        self.assertEqual(run.returncode != 0, fail, run.stdout)
        return run.stdout.strip()

    def git(self, *args, **kwargs):
        return self.command("git", *args, **kwargs)

    def snapshot(self, repo=None):
        root = repo or self.repo
        index = Path(self.git("rev-parse", "--path-format=absolute", "--git-path", "index", repo=root))
        files = {f.relative_to(root): f.read_bytes() for f in root.rglob("*")
                 if ".git" not in f.relative_to(root).parts and f.is_file()}
        return index.read_bytes(), files

    def check(self, *args, fail=False):
        before = self.snapshot()
        try:
            return self.command(sys.executable, CHECKER, *args, fail=fail)
        finally:
            self.assertEqual(before, self.snapshot(), "Check modified the index or working tree")

    def test_check_and_sync_preserve_empty_and_partially_staged_index(self):
        self.write(LOG, "## [DRAFT]\n\nSelected\n\n## [1.0.0]\n\nFirst\n")
        stale = self.check(fail=True)
        for text in (NOTES, INDEX, "--sync-changelog"):
            self.assertIn(text, stale)
        self.check("--staged")
        self.git("add", LOG)
        self.write(LOG, "## [DRAFT]\n\nParallel\n\n## [1.0.0]\n\nFirst\n")
        self.assertIn(NOTES, self.check("--staged", fail=True))
        before, _ = self.snapshot()
        self.command(sys.executable, CHECKER, "--sync-changelog")
        self.assertEqual(before, self.snapshot()[0])
        self.assertIn("Parallel", (self.repo / NOTES).read_text())
        self.check()
        self.assertIn(NOTES, self.check("--staged", fail=True))
        self.check("--staged", "--sync-changelog", fail=True)

    def test_trim_only_on_explicit_sync_after_validating_all_inputs(self):
        log = "## [DRAFT]\n## [2.0.0-beta1]\n" + "".join(f"## [1.0.{i}]\n" for i in range(10, -1, -1))
        self.write(LOG, log)
        self.assertIn(LOG, self.check(fail=True))
        original = (self.repo / INDEX).read_bytes()
        self.write(INDEX, "-- missing release index\n")
        self.check("--sync-changelog", fail=True)
        (self.repo / INDEX).write_bytes(original)
        before, _ = self.snapshot()
        self.command(sys.executable, CHECKER, "--sync-changelog")
        self.assertEqual(before, self.snapshot()[0])
        for name in (LOG, NOTES, INDEX):
            data = (self.repo / name).read_text()
            self.assertIn("DRAFT", data)
            self.assertIn("2.0.0-beta1", data)
            self.assertIn("1.0.1", data)
            self.assertNotIn("1.0.0", data)
        self.check()

    def test_staged_lua_and_missing_locale(self):
        self.write("Module.lua", "local value = flag or true\n")
        self.check("--staged")
        self.assertIn("OR-TRUE", self.check(fail=True))
        self.git("add", "Module.lua")
        self.write("Module.lua", "local value = true\n")
        self.check()
        self.assertIn("OR-TRUE", self.check("--staged", fail=True))
        self.git("rm", "--cached", "Locales/enUS.lua")
        self.assertIn("LOCALE-MISSING", self.check("--staged", fail=True))

    def setup_hook(self):
        for name in (HOOK, INSTALLER):
            (self.repo / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(SOURCE / name, self.repo / name)
        self.git("add", INSTALLER)
        self.git("add", "--chmod=+x", HOOK)
        self.git("commit", "-m", "fixture hook")

    def install(self, *args, **kwargs):
        return self.command("pwsh", "-NoProfile", "-File", INSTALLER, *args, **kwargs)

    def test_install_fails_closed_without_worktree_config_or_with_conflict(self):
        self.setup_hook()
        self.assertIn("worktreeConfig", self.install("-Install", fail=True))
        self.git("config", "--local", "--get", "core.hooksPath", fail=True)
        self.git("config", "extensions.worktreeConfig", "true")
        self.git("config", "--worktree", "core.hooksPath", "custom")
        self.install("-Install", fail=True)
        self.assertEqual(self.git("config", "--worktree", "core.hooksPath"), "custom")

    def test_linked_hook_checks_selected_commit_and_leaves_other_worktree_untouched(self):
        self.setup_hook()
        self.git("config", "extensions.worktreeConfig", "true")
        linked = self.repo.parent / "linked checkout"
        self.git("worktree", "add", "-b", "linked", linked)
        self.write(CHECKER, "raise SystemExit('primary checker ran')\n")
        self.write(LOG, "## [DRAFT]\nPrimary\n")
        self.git("add", LOG)
        primary = self.snapshot()
        self.install(repo=linked, fail=True)
        self.install("-Install", repo=linked)
        self.install(repo=linked)
        self.git("config", "--get", "core.hooksPath", fail=True)
        self.write(LOG, "## [DRAFT]\nSelected\n", linked)
        self.git("add", LOG, repo=linked)
        self.write(LOG, "## [DRAFT]\nParallel\n", linked)
        self.write("Module.lua", "local value = true\n", linked)
        before = self.snapshot(linked)
        self.assertIn(NOTES, self.git("hook", "run", "pre-commit", repo=linked, fail=True))
        self.assertEqual(before, self.snapshot(linked))
        self.git("commit", "--only", "-m", "select only module", "--", "Module.lua", repo=linked)
        self.assertEqual(self.git("diff", "--name-only", "HEAD^", "HEAD", repo=linked), "Module.lua")
        self.assertIn("Selected", self.git("show", ":" + LOG, repo=linked))
        self.assertIn("Parallel", (linked / LOG).read_text())
        self.assertEqual(primary, self.snapshot())


if __name__ == "__main__":
    unittest.main()
