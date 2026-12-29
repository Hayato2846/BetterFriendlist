"""Offline release fixtures. No Discord or GitHub credentials or live requests."""

import hashlib
import io
import json
from types import SimpleNamespace
import tempfile
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch
import urllib.error

TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
import bfl_discord as discord

TAG = "v3.3.0-beta1"
COMMIT = "a" * 40


class Formatting(unittest.TestCase):
    def test_existing_announcements_match_original_workflow(self):
        # Captured with a stubbed webhook before extracting the release.yml formatter.
        for tag, sizes, digest in (
            ("v3.2.9", [1], "2bac384da35121414db32642299ec38c4bfdd4f8efb89c49b6363a38dc28d63d"),
            (TAG, [2, 1], "f02456f9fcf23131467be92242c7c289515e06da1f584859d73b132217446a4f"),
        ):
            with self.subTest(tag=tag):
                source = subprocess.run(["git", "show", f"refs/tags/{tag}:CHANGELOG.md"],
                                        cwd=TOOLS, capture_output=True, encoding="utf-8")
                if source.returncode:
                    self.skipTest("Historical release fixture needs the published tag")
                payloads = discord.format_release(tag, source.stdout)
                self.assertEqual([len(p["embeds"]) for p in payloads], sizes)
                self.assertEqual(hashlib.sha256(json.dumps(payloads, sort_keys=True).encode()).hexdigest(), digest)

    def test_category_colors_and_client_headings(self):
        for version, color in (("3.3.0", 0xFFD700), ("3.3.0-beta2", 0x5865F2)):
            with self.subTest(version=version):
                notes = (f"## [{version}]\nIntroduction\n### All WoW Versions\n#### Added\n- New\n"
                         "#### Improved\n- Better\n### WoW Retail & WoW Forever\n#### Fixed\n- Fixed\n"
                         "### WoW Classic\n#### Compatibility\n- Supported\n#### Other\n- Extra\n---")
                payload, = discord.format_release("v" + version, notes)
                intro, *sections = payload["embeds"]
                self.assertEqual(intro["color"], color)
                self.assertIn("[CurseForge]", intro["description"])
                self.assertEqual("**Beta Version:**" in intro["description"], "beta" in version)
                self.assertTrue(intro["description"].endswith("Introduction"))
                self.assertEqual([(e["color"], e["description"]) for e in sections], [
                    (0x57F287, "**All WoW Versions \u2014 Added**\n- New"),
                    (0x3498DB, "**All WoW Versions \u2014 Improved**\n- Better"),
                    (0xE67E22, "**WoW Retail & WoW Forever \u2014 Fixed**\n- Fixed"),
                    (0x9B59B6, "**WoW Classic \u2014 Compatibility**\n- Supported"),
                    (color, "**WoW Classic \u2014 Other**\n- Extra"),
                ])

    def test_categories_ignore_fences_and_empty_sections(self):
        code = "```text\n### WoW Classic\n#### Fixed\n---\n```"
        notes = ("## [3.3.0]\n### WoW Forever\n#### Added\n\n#### Improved\n" + code
                 + "\n##### Details\n- More\n#### Fixed\n---")
        payload, = discord.format_release("v3.3.0", notes)
        intro, section = payload["embeds"]
        self.assertIn("[WoWInterface]", intro["description"])
        self.assertEqual(section["color"], 0x3498DB)
        self.assertEqual(section["description"], "**WoW Forever \u2014 Improved**\n" + code + "\n**Details**\n- More")

    def test_category_continuations_keep_color_label_and_all_text(self):
        body = "- A short fix\n" * 280 + "X" * 4090 + "\n" + "\N{MUSICAL SYMBOL G CLEF}" * 6000
        notes = "## [3.3.0]\n### WoW Forever\n#### Fixed\n" + body
        messages = discord.format_release("v3.3.0", notes)
        self.assertGreater(len(messages), 2)
        label = "**WoW Forever \u2014 Fixed**\n"
        parts = []
        for i, message in enumerate(messages):
            embeds = message["embeds"]
            self.assertTrue(1 <= len(embeds) <= 10)
            self.assertEqual(embeds[0]["title"].endswith("(continued)"), i > 0)
            size = 0
            for embed in embeds:
                text = embed["description"]
                self.assertLessEqual(discord.discord_length(text), 4096)
                size += discord.discord_length(text + embed.get("title", "") + embed.get("footer", {}).get("text", ""))
                if not i and embed is embeds[0]:
                    continue
                self.assertEqual(embed["color"], 0xE67E22)
                self.assertTrue(text.startswith(label))
                self.assertTrue(text[len(label):].strip())
                parts.append(text[len(label):])
            self.assertLessEqual(size, 6000)
        self.assertEqual("".join(parts), body)

    def test_many_categories_obey_message_embed_limit(self):
        notes = "## [3.3.0]\n" + "".join(f"### Client {i}\n#### Added\n- Item {i}\n" for i in range(12))
        messages = discord.format_release("v3.3.0", notes)
        self.assertEqual([len(p["embeds"]) for p in messages], [10, 3])
        self.assertEqual(messages[1]["embeds"][0]["description"], "**Client 9 \u2014 Added**\n- Item 9")

    def test_message_and_embed_limits_preserve_long_unicode_lines(self):
        body = "#### Title\n---\n\N{MUSICAL SYMBOL G CLEF}" + ("字\N{MUSICAL SYMBOL G CLEF}" * 12000)
        payloads = discord.format_release(TAG, "## [3.3.0-beta1]\n" + body + "\n## [3.2.9]\nold")
        descriptions = []
        for payload in payloads:
            self.assertTrue(1 <= len(payload["embeds"]) <= 10)
            size = 0
            for embed in payload["embeds"]:
                text = embed["description"]
                self.assertLessEqual(len(text.encode("utf-16-le")), 4096 * 2)
                descriptions.append(text)
                size += len((text + embed.get("title", "") + embed.get("footer", {}).get("text", "")).encode("utf-16-le"))
            self.assertLessEqual(size, 6000 * 2)
        self.assertTrue("".join(descriptions).endswith(body.replace("#### Title\n---", "**Title**")))

    def test_only_real_release_headings_delimit_notes(self):
        release = ("## [1.2.3] - 2026-12-26\nCurrent\n### [Known issues](help)\n"
                   "Inline ## [link]\n```text\n## [2.4.0]\n```\nLast part\n## [1.2.2]\nold")
        payload, = discord.format_release("v1.2.3", release)
        body = payload["embeds"][0]["description"]
        self.assertIn("### [Known issues](help)", body)
        self.assertIn("## [2.4.0]", body)
        self.assertTrue(body.endswith("Last part"))
        with self.assertRaises(ValueError):
            discord.format_release("v2.4.0", release)

    def test_stable_section_and_missing_correction(self):
        release = "## [1.2.3]\n#### Fixed\n```lua\n#### leave\n---\n```\n## [1.2.2]\nold"
        payload, = discord.format_release("v1.2.3", release)
        self.assertEqual(payload["username"], "BetterFriendlist Release")
        self.assertTrue(payload["embeds"][0]["description"].endswith("**Fixed**\n```lua\n#### leave\n---\n```"))
        with self.assertRaises(ValueError):
            discord.format_release(TAG, release)
        with self.assertRaises(ValueError):
            discord.format_release("v1.2.3:README.md", release)


WEBHOOK = "https://discord.com/api/webhooks/10/test-token?wait=false&thread_id=30"
LINK = "https://discord.com/channels/20/30/"


class Delivery(unittest.TestCase):
    def setUp(self):
        stream = patch("sys.stdout", new=io.StringIO())
        stream.start()
        self.addCleanup(stream.stop)
        self.notes = "## [3.3.0-beta1]\n" + "Some release notes\n" * 400
        self.messages = discord.format_release(TAG, self.notes)
        self.assertEqual(len(self.messages), 2)
        self.remote = {}
        self.writes = []
        self.fail_on = None
        self.ledger = io.StringIO()
        self.api = discord.Webhook(WEBHOOK)
        guard = patch("urllib.request.OpenerDirector.open", side_effect=self.respond)
        guard.start()
        self.addCleanup(guard.stop)

    def respond(self, request, timeout):
        self.assertEqual(timeout, 30)
        method = request.get_method()
        url = request.full_url
        if method == "POST":
            self.assertTrue(url.endswith("?thread_id=30&wait=true"))
            if len(self.remote) == self.fail_on:
                raise TimeoutError("test-token")
            mid = str(100 + len(self.remote))
        else:
            self.assertTrue(url.endswith("?thread_id=30"))
            if "/messages/" not in url:
                return io.BytesIO(b'{"id":"10","guild_id":"20","channel_id":"25"}')
            mid = url.split("?")[0].split("/")[-1]
        if method != "GET":
            payload = json.loads(request.data)
            self.assertEqual(payload["allowed_mentions"], {"parse": []})
            self.writes.append((method, mid))
            self.remote[mid] = {"id": mid, "channel_id": "30", "webhook_id": "10", "embeds": payload["embeds"]}
        return io.BytesIO(json.dumps(self.remote[mid]).encode())

    def plan(self, mode="publish", links="", previous=None):
        return discord.plan(self.api, TAG, COMMIT, self.messages, mode, links, previous)

    def send(self, plan):
        discord.deliver(self.api, plan, self.ledger)
        return [json.loads(line) for line in self.ledger.getvalue().splitlines()]

    def test_category_colors_are_verified_on_resume_and_correction(self):
        tag = "v3.3.0-beta2"
        notes = "## [3.3.0-beta2]\n### WoW Classic\n#### Fixed\n- Fixed\n"
        messages = discord.format_release(tag, notes)
        self.send(discord.plan(self.api, tag, COMMIT, messages, "publish", ""))
        self.remote["100"]["embeds"][1]["color"] = 0x5865F2
        with self.assertRaisesRegex(ValueError, "differ"):
            discord.plan(self.api, tag, COMMIT, messages, "resume", LINK + "100")
        self.send(discord.plan(self.api, tag, COMMIT, messages, "correct", LINK + "100"))
        self.send(discord.plan(self.api, tag, COMMIT, messages, "resume", LINK + "100"))
        self.assertEqual(self.writes, [("POST", "100"), ("PATCH", "100")])
        self.assertEqual(self.remote["100"]["embeds"][1]["color"], 0xE67E22)

    def test_abort_after_first_confirmation_resume_only_missing_tail(self):
        self.fail_on = 1
        with self.assertRaisesRegex(ValueError, "reach"):
            self.send(self.plan())
        receipt, = [json.loads(line) for line in self.ledger.getvalue().splitlines()]
        self.assertEqual([receipt[k] for k in ("tag", "commit", "channel_id", "part", "message_id")],
                         [TAG, COMMIT, "30", 1, "100"])
        self.assertRegex(receipt["text_sha256"], r"^[a-f0-9]{64}$")
        self.assertNotIn("test-token", self.ledger.getvalue())
        self.fail_on = None
        self.send(self.plan("resume", LINK + "100"))
        self.assertEqual(self.writes, [("POST", "100"), ("POST", "101")])
        self.send(self.plan("resume", LINK + "100 " + LINK + "101"))
        self.assertEqual(len(self.writes), 2)

    def test_validate_entire_target_set_before_multi_message_edit(self):
        self.send(self.plan())
        self.writes.clear()
        both = LINK + "100 " + LINK + "101"
        for mid in self.remote:
            self.remote[mid]["embeds"][0]["description"] = "previous " + mid
        with self.assertRaises(ValueError):
            self.plan("resume", both)
        for key in ("channel_id", "id", "webhook_id"):
            with self.subTest(key=key), patch.dict(self.remote["101"], {key: "32"}):
                with self.assertRaises(ValueError):
                    self.plan("correct", both)
        for links in (LINK + "100", both.replace("/30/", "/99/"), both.replace("/20/", "/29/"),
                      both.replace("101", "100"), LINK + "101 " + LINK + "100"):
            with self.subTest(links=links), self.assertRaises(ValueError):
                self.plan("correct", links)
        edit = self.plan("correct", both)
        self.assertEqual(self.writes, [])
        self.send(edit)
        self.assertEqual(self.writes, [("PATCH", "100"), ("PATCH", "101")])

    def test_mismatched_message_counts_require_explicit_choice(self):
        self.send(self.plan())
        self.writes.clear()
        self.assertEqual(self.plan("append", LINK + "100")["parts"][1]["action"], "post")
        self.messages.pop()
        both = LINK + "100 " + LINK + "101"
        for operation in ("correct", "resume", "append"):
            with self.assertRaises(ValueError):
                self.plan(operation, both)
        self.send(self.plan("keep-surplus", both))
        self.assertEqual(self.writes, [])

    def test_retry_explicit_rate_limit_only(self):
        def error(code):
            return urllib.error.HTTPError(WEBHOOK, code, "test-token", {"Retry-After": "0.5"}, None)

        with patch("time.sleep") as sleep, patch("urllib.request.OpenerDirector.open",
                side_effect=[error(429), io.BytesIO(b'{"ok":true}')]):
            self.assertEqual(self.api.request(), {"ok": True})
            sleep.assert_called_once_with(0.5)
        for code in (400, 500):
            with patch("urllib.request.OpenerDirector.open", side_effect=[error(code)]), \
                    self.assertRaisesRegex(ValueError, str(code)) as seen:
                self.api.request()
            self.assertNotIn("test-token", str(seen.exception))


    def test_receipt_must_be_verified_before_sending_next_part(self):
        def wrong_content(request, timeout):
            result = json.load(self.respond(request, timeout))
            if request.get_method() == "POST":
                result["embeds"][0]["description"] = "unexpected"
            return io.BytesIO(json.dumps(result).encode())

        with patch("urllib.request.OpenerDirector.open", side_effect=wrong_content), self.assertRaises(ValueError):
            self.send(self.plan())
        self.assertEqual(self.writes, [("POST", "100")])
        self.assertFalse(json.loads(self.ledger.getvalue())["verified"])

    def test_reject_omitted_confirmed_id_and_duplicate_auto_attempt(self):
        self.send(self.plan())
        previous = {"claim": 39, "count": 2, "ids_sha256": discord.sha256(["100", "101"])}
        for mode, links in (("publish", ""), ("resume", "none"), ("resume", LINK + "100"),
                            ("append", LINK + "100")):
            with self.subTest(mode=mode), self.assertRaises(ValueError):
                self.plan(mode, links, previous)

    def test_manual_approval_binds_preview_existing_content_commit_and_attempt(self):
        self.fail_on = 1
        with self.assertRaises(ValueError):
            self.send(self.plan())
        self.fail_on = None
        self.writes.clear()
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            (path / "out").touch()
            env = dict(DISCORD_WEBHOOK=WEBHOOK, VERSION=TAG, DISCORD_MODE="resume",
                       DISCORD_MESSAGE_LINK=LINK + "100", GITHUB_EVENT_NAME="workflow_dispatch",
                       GITHUB_REF="refs/heads/main", GITHUB_RUN_ATTEMPT="1", GITHUB_OUTPUT=str(path / "out"))
            with patch.object(discord, "os", SimpleNamespace(environ=env)), \
                    patch.object(discord, "release_source", return_value=(COMMIT, self.notes)) as source, \
                    patch.object(discord, "prior_attempt", return_value={"claim": 1}) as previous:
                discord.workflow("prepare", path)
                preview = json.loads((path / "preview.json").read_text(encoding="utf-8"))
                self.assertEqual([p["action"] for p in preview["parts"]], ["verify", "post"])
                self.assertNotIn("test-token", json.dumps(preview))
                self.assertEqual(self.writes, [])
                self.assertNotIn("approved=true", (path / "out").read_text())
                env["DISCORD_APPROVAL"] = preview["approval"]
                with self.assertRaises(ValueError):
                    discord.workflow("prepare", path)
                env["CHANNEL_CHECKED"] = "true"
                source.return_value = ("b" * 40, self.notes)
                with self.assertRaises(ValueError):
                    discord.workflow("prepare", path)
                source.return_value = (COMMIT, self.notes)
                previous.return_value = {"claim": 2}
                with self.assertRaises(ValueError):
                    discord.workflow("prepare", path)
                previous.return_value = {"claim": 1}
                discord.workflow("prepare", path)
                self.assertIn("approved=true", (path / "out").read_text())
                self.assertEqual(self.writes, [])
                with patch.dict(self.remote["100"]["embeds"][0], {"description": "changed"}):
                    with self.assertRaises(ValueError):
                        discord.workflow("apply", path)
                self.assertEqual(self.writes, [])
                discord.workflow("apply", path)
                self.assertEqual(self.writes, [("POST", "101")])

    def test_reruns_non_main_and_manual_publish_rejected_before_delivery(self):
        for event, ref, mode, attempt in (
            ("push", f"refs/tags/{TAG}", "publish", "2"),
            ("workflow_dispatch", "refs/heads/feature", "resume", "1"),
            ("workflow_dispatch", "refs/heads/main", "publish", "1"),
        ):
            env = dict(GITHUB_EVENT_NAME=event, GITHUB_REF=ref, GITHUB_RUN_ATTEMPT=attempt,
                       VERSION=TAG, DISCORD_MODE=mode, DISCORD_WEBHOOK=WEBHOOK)
            with self.subTest(event=event, ref=ref), patch.object(discord, "os", SimpleNamespace(environ=env)), \
                    tempfile.TemporaryDirectory() as temp, self.assertRaises(ValueError):
                discord.workflow("prepare", Path(temp))
        self.assertFalse(self.writes)


    def test_partial_run_index_survives_failed_confirmation_and_prevents_replay(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            env = dict(DISCORD_WEBHOOK=WEBHOOK, VERSION=TAG, DISCORD_MODE="publish", GITHUB_EVENT_NAME="push",
                       GITHUB_REF=f"refs/tags/{TAG}", GITHUB_RUN_ATTEMPT="1", GITHUB_OUTPUT=str(path / "out"))
            with patch.object(discord, "os", SimpleNamespace(environ=env)), \
                    patch.object(discord, "release_source", return_value=(COMMIT, self.notes)), \
                    patch.object(discord, "prior_attempt", return_value=None):
                discord.workflow("prepare", path)
                self.fail_on = 1
                with self.assertRaises(ValueError):
                    discord.workflow("apply", path)
            name = (path / "out").read_text().split("receipts=")[1].strip()
            self.assertEqual(name, "bfl-discord-receipts-1-" + discord.sha256(["100"]))
            self.assertEqual(json.loads((path / "receipts.jsonl").read_text())["message_id"], "100")
        responses = [
            {"total_count": 1, "artifacts": [{"id": 73, "expired": False, "workflow_run": {"id": 97}}]},
            {"total_count": 1, "artifacts": [{"name": name, "expired": False}]},
        ]
        with patch("subprocess.check_output", side_effect=[json.dumps(r) for r in responses]):
            prior = discord.prior_attempt(TAG)
        self.assertEqual(prior, {"claim": 73, "count": 1, "ids_sha256": discord.sha256(["100"])})
        with self.assertRaises(ValueError):
            self.plan("resume", "none", prior)

    def test_nonrelease_title_and_expired_code_block_manual_apply(self):
        self.send(self.plan())
        self.writes.clear()
        both = LINK + "100 " + LINK + "101"
        preview = self.plan("correct", both)
        with patch("time.time", return_value=100):
            code = discord.approval_code(preview, WEBHOOK, "")
        with patch("time.time", return_value=3701), self.assertRaises(ValueError):
            discord.approval_code(preview, WEBHOOK, code)
        self.remote["101"]["embeds"][0]["title"] = "Version 3.2.9 released!"
        with self.assertRaises(ValueError):
            self.plan("correct", both)
        self.assertEqual(self.writes, [])


    def test_interrupted_attempt_cannot_hide_older_confirmations(self):
        claims = [{"id": 71, "workflow_run": {"id": 400}}, {"id": 74, "workflow_run": {"id": 500}}]
        digest = discord.sha256(["100"])
        earlier = [{"name": "bfl-discord-receipts-1-" + digest}]
        with patch.object(discord, "artifacts", side_effect=[claims, [], earlier]):
            self.assertEqual(discord.prior_attempt(TAG), {"claim": 74, "count": 1, "ids_sha256": digest})

    def test_rate_limit_without_header_uses_retry_after_body(self):
        error = urllib.error.HTTPError(WEBHOOK, 429, "limited", {}, io.BytesIO(b'{"retry_after": 0.4}'))
        with patch("time.sleep") as sleep, patch("urllib.request.OpenerDirector.open",
                side_effect=[error, io.BytesIO(b'{"ok":true}')]):
            self.assertEqual(self.api.request(), {"ok": True})
            sleep.assert_called_once_with(0.4)

    def test_refuse_targets_with_non_announcement_content_or_ambiguous_threads(self):
        self.send(self.plan())
        self.writes.clear()
        with patch.dict(self.remote["101"], {"content": "unrelated"}), self.assertRaises(ValueError):
            self.plan("correct", LINK + "100 " + LINK + "101")
        with self.assertRaises(ValueError):
            discord.Webhook(WEBHOOK + "&thread_id=40")
        self.assertEqual(self.writes, [])
