"""Build BetterFriendlist announcements and reconcile confirmed Discord webhook messages."""

import hashlib
import hmac
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

RELEASE_TAG = re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+(?:-beta[0-9]*)?")
EMBED_DESCRIPTION_LIMIT = 4096
MESSAGE_EMBED_TEXT_LIMIT = 6000
MESSAGE_EMBED_LIMIT = 10
CATEGORY_COLORS = {
    "added": 0x57F287,
    "improved": 0x3498DB,
    "fixed": 0xE67E22,
    "compatibility": 0x9B59B6,
}


def discord_length(text):
    # Count UTF-16 units conservatively for characters such as emoji.
    return len(text.encode("utf-16-le")) // 2


def split_description(text, limit, capacity):
    # Decode only complete characters if the limit falls inside a surrogate pair.
    prefix = text[:limit].encode("utf-16-le")[:limit * 2].decode("utf-16-le", errors="ignore")
    if len(prefix) == len(text):
        return text, ""

    # Move intact lines to the next message if the current one has too little room.
    end = prefix.rfind("\n") + 1
    if not end:
        next_line = text[:EMBED_DESCRIPTION_LIMIT + 1].partition("\n")[0]
        if limit < capacity and discord_length(next_line) <= capacity:
            return "", text

        # An oversized line can span embeds. Prefer splitting between words.
        end = prefix.rfind(" ") + 1 or len(prefix)
    return text[:end], text[end:]


def build_messages(sections, title, footer):
    message_title = title
    embeds = []
    for label, description, color in sections:
        # Repeat the client and category on every fragment, including across messages.
        prefix = f"**{label}**\n" if label else ""
        overhead = discord_length(prefix)
        capacity = EMBED_DESCRIPTION_LIMIT - overhead
        if capacity < 2:
            raise ValueError("Changelog heading leaves no room for release notes.")
        while description:
            if not embeds:
                remaining = MESSAGE_EMBED_TEXT_LIMIT - discord_length(message_title) - discord_length(footer)
            limit = min(capacity, remaining - overhead)
            chunk = ""
            if len(embeds) < MESSAGE_EMBED_LIMIT and limit > 0:
                chunk, description = split_description(description, limit, capacity)
            if not chunk:
                if not embeds:
                    raise ValueError("Cannot fit the release notes into a Discord message.")
                yield embeds
                embeds = []
                message_title = f"{title} (continued)"
                continue
            if not chunk.strip():
                continue

            embed = {"description": prefix + chunk, "color": color}
            if not embeds:
                embed.update(title=message_title, footer={"text": footer})
            embeds.append(embed)
            remaining -= overhead + discord_length(chunk)
    if embeds:
        yield embeds


def markdown_sections(markdown, categorized):
    """Keep the introduction and each client/category pair in source order."""
    scope = category = ""
    lines = []
    fenced = False
    for line in markdown.splitlines():
        stripped = line.strip()
        if stripped.startswith("```"):
            fenced = not fenced
        elif not fenced:
            if stripped == "---":
                continue
            heading = re.fullmatch(r"(#{3,6})\s+(.+?)(?:\s+#+)?", stripped)
            if heading:
                level, text = len(heading[1]), heading[2]
                if categorized and level in (3, 4):
                    yield scope, category, "\n".join(lines).strip()
                    lines = []
                    if level == 3:
                        scope, category = text, ""
                    else:
                        category = text
                    continue
                if level >= 4:
                    line = f"**{text}**"
        lines.append(line)
    yield scope, category, "\n".join(lines).strip()


def release_section(changelog, version):
    """Only level-two release headings outside code blocks delimit a version."""
    lines = []
    active = fenced = False
    for line in changelog.splitlines():
        if line.strip().startswith("```"):
            fenced = not fenced
        heading = None if fenced else re.fullmatch(
            r"## \[(DRAFT|\d+\.\d+\.\d+(?:-[\w.-]+)?)\](?:[ \t]*-[ \t]*\d{4}-\d{2}-\d{2})?[ \t]*", line)
        if heading:
            if active:
                break
            active = heading[1] == version
        elif active:
            lines.append(line)
    return "\n".join(lines).strip()


def format_release(tag, changelog, *, fallback=False):
    if not RELEASE_TAG.fullmatch(tag):
        raise ValueError("Provide a stable or beta release tag.")
    clean_version = tag[1:]
    version, suffix, number = clean_version.partition("-beta")
    is_beta = bool(suffix)
    # Recovery from main must reproduce the single-color messages through v3.3.0-beta1.
    release = tuple(map(int, version.split(".")))
    categorized = release > (3, 3, 0) or (
        release == (3, 3, 0) and (not is_beta or int(number or 0) >= 2)
    )
    parts = markdown_sections(release_section(changelog, clean_version), categorized)
    _, _, body = next(parts)
    sections = [(scope, category, text) for scope, category, text in parts if text]
    if not body and not sections:
        if not fallback:
            raise ValueError("The tag has no matching release notes.")
        body = "New beta version available for testing!" if is_beta else "New version released!"

    links = (
        "[CurseForge](https://www.curseforge.com/wow/addons/betterfriendlist/files) | "
        "[Wago](https://addons.wago.io/addons/betterfriendlist/versions) | "
        "[WoWInterface](https://www.wowinterface.com/downloads/info26984-BetterFriendlist.html)"
    )

    beta_notice = ""
    if is_beta:
        beta_notice = (
            "**Beta Version:** This is a preview build for testing before the next stable release. "
            "Please report issues on Discord or GitHub.\n\n"
        )

    embed_title = (
        f"Beta Version {clean_version} available for testing!"
        if is_beta
        else f"Version {clean_version} released!"
    )
    embed_color = 0x5865F2 if is_beta else 0xFFD700  # Discord blurple for beta, gold for stable
    webhook_username = "BetterFriendlist Beta" if is_beta else "BetterFriendlist Release"
    footer_text = (
        "BetterFriendlist Beta - World of Warcraft Addon"
        if is_beta
        else "BetterFriendlist - World of Warcraft Addon"
    )

    blocks = [("", f"{links}\n\n{beta_notice}{body}".rstrip(), embed_color)]
    for scope, category, text in sections:
        label = " \u2014 ".join(filter(None, (scope, category)))
        blocks.append((label, text, CATEGORY_COLORS.get(category.casefold(), embed_color)))
    return [
        {
            "username": webhook_username,
            "avatar_url": "https://media.forgecdn.net/avatars/thumbnails/1514/711/64/64/638983629917728143.png",
            "embeds": embeds,
        }
        for embeds in build_messages(blocks, embed_title, footer_text)
    ]


def canonical(data):
    return json.dumps(data, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")


def sha256(data):
    return hashlib.sha256(canonical(data)).hexdigest()


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


class Webhook:
    def __init__(self, url):
        self.url = urllib.parse.urlsplit(url)
        path = re.fullmatch(r"/api/(?:v[0-9]+/)?webhooks/([0-9]+)/[A-Za-z0-9._-]+/?", self.url.path)
        if (self.url.scheme != "https" or self.url.netloc not in ("discord.com", "discordapp.com")
                or not path or self.url.fragment):
            raise ValueError("Check the DISCORD_WEBHOOK secret.")
        self.id = path[1]
        self.query = [(k, v) for k, v in urllib.parse.parse_qsl(self.url.query, keep_blank_values=True)
                      if k != "wait"]
        threads = [v for k, v in self.query if k == "thread_id"]
        if len(threads) > 1 or (threads and not threads[0].isdecimal()):
            raise ValueError("Check the Discord webhook thread.")
        self.thread = threads[0] if threads else None
        self.client = urllib.request.build_opener(NoRedirect)

    def request(self, method="GET", message_id=None, payload=None):
        path = self.url.path.rstrip("/")
        if message_id:
            path += f"/messages/{message_id}"
        params = self.query + ([("wait", "true")] if method == "POST" else [])
        endpoint = self.url._replace(path=path, query=urllib.parse.urlencode(params)).geturl()
        request = urllib.request.Request(
            endpoint, method=method, data=canonical(payload) if payload else None,
            headers={"Content-Type": "application/json", "User-Agent": "GitHub-Action"},
        )
        for attempt in range(3):
            try:
                with self.client.open(request, timeout=30) as response:
                    return json.load(response)
            except urllib.error.HTTPError as error:
                with error:
                    if error.code != 429 or attempt == 2:
                        raise ValueError(f"Discord returned HTTP {error.code}. Check the channel before retrying.") from None
                    delay = error.headers.get("Retry-After") or json.load(error)["retry_after"]
                    time.sleep(float(delay))
            except (OSError, ValueError):
                raise ValueError("Could not reach Discord or confirm its response. Check the channel.") from None


def embeds_of(message):
    # Discord can trim boundary whitespace and enrich embeds with server-only metadata.
    result = []
    for embed in message["embeds"]:
        item = {key: embed[key] for key in ("title", "color", "footer") if key in embed}
        item["description"] = embed["description"].strip()
        result.append(item)
    return result


def verify_identity(message, api, channel, mid):
    if any(message.get(field) for field in ("content", "attachments", "components")):
        raise ValueError("Target contains non-announcement content.")
    if (message.get("webhook_id") != api.id or message.get("channel_id") != channel
            or not re.fullmatch(r"[1-9][0-9]*", message.get("id", ""))
            or (mid and message["id"] != mid)):
        raise ValueError("Discord returned a different webhook, channel or message ID.")


def plan(api, tag, commit, messages, mode, links, previous=None):
    """Read every target before proposing an edit or a missing tail."""
    hook = api.request()
    channel = api.thread or hook["channel_id"]
    if hook["id"] != api.id or not channel.isdecimal():
        raise ValueError("Could not confirm the Discord webhook destination.")
    ids = []
    if mode != "publish" and not (mode == "resume" and links.strip() == "none"):
        for link in links.split():
            match = re.fullmatch(r"https://discord\.com/channels/([0-9]+)/([0-9]+)/([1-9][0-9]*)", link)
            if (not match or match[1] != hook["guild_id"] or match[2] != channel
                    or (ids and int(match[3]) <= int(ids[-1]))):
                raise ValueError("Supply unique Discord links in posting order in the webhook channel.")
            ids.append(match[3])
        if not ids:
            raise ValueError("Provide every existing message link.")
    if not {
        "publish": not links and not previous,
        "resume": len(ids) <= len(messages),
        "correct": len(ids) == len(messages),
        "append": 0 < len(ids) < len(messages),
        "keep-surplus": len(ids) > len(messages),
    }.get(mode):
        raise ValueError(f"Check the operation, prior attempt and part counts ({len(ids)} links, {len(messages)} parts).")
    if previous and previous.get("count") and sha256(ids[:previous["count"]]) != previous["ids_sha256"]:
        raise ValueError("The links omit or replace previously confirmed IDs. Reconcile the channel.")
    parts = []
    for index in range(max(len(messages), len(ids))):
        mid = ids[index] if index < len(ids) else None
        payload = messages[index] if index < len(messages) else None
        old = None
        action = "post"
        if mid:
            target = api.request(message_id=mid)
            verify_identity(target, api, channel, mid)
            old = embeds_of(target)
            title = messages[0]["embeds"][0]["title"] + (" (continued)" if index else "")
            if not old or old[0].get("title") != title:
                raise ValueError("The Discord title does not match the release or part.")
            if not payload:
                action = "keep-surplus"
            elif old == embeds_of(payload):
                action = "verify"
            elif mode == "resume":
                raise ValueError("Existing parts differ. Review a correction before resuming.")
            else:
                action = "edit"
        parts.append({"message_id": mid, "action": action, "before": old, "after": payload})
    return {"tag": tag, "commit": commit, "channel_id": channel, "mode": mode,
            "previous": previous, "parts": parts}


def deliver(api, preview, ledger):
    """Append each confirmed result immediately, including a rejected response with an ID."""
    last_id = 0
    for part, item in enumerate(preview["parts"], 1):
        action, mid = item["action"], item["message_id"]
        actual = item["before"]
        payload = item["after"]
        if action in ("post", "edit"):
            data = payload.copy() if action == "post" else {"embeds": payload["embeds"]}
            data["allowed_mentions"] = {"parse": []}
            result = api.request("POST" if action == "post" else "PATCH", mid, data)
            verify_identity(result, api, preview["channel_id"], mid)
            mid = result["id"]
            actual = embeds_of(result)
        valid = int(mid) > last_id and (not payload or actual == embeds_of(payload))
        receipt = {key: preview[key] for key in ("tag", "commit", "channel_id")}
        text = [[e.get("title", ""), e["description"], e.get("footer", {}).get("text", "")] for e in actual]
        receipt.update(part=part, message_id=mid, action=action, text_sha256=sha256(text), verified=valid)
        print(json.dumps(receipt), file=ledger, flush=True)
        print(json.dumps(receipt), flush=True)
        if not valid:
            raise ValueError("Discord returned unexpected content or order. Reconcile the channel.")
        last_id = int(mid)


def release_source(tag, initial):
    def git(*args):
        return subprocess.check_output(["git", *args], encoding="utf-8")

    commit = git("rev-parse", "--verify", f"refs/tags/{tag}^{{commit}}").strip()
    if initial and git("rev-parse", "HEAD").strip() != commit:
        raise ValueError("Release tag no longer identifies the packaged commit.")
    return commit, git("show", f"{commit}:CHANGELOG.md")


def artifacts(endpoint):
    data = json.loads(subprocess.check_output(
        ["gh", "api", "repos/{owner}/{repo}/actions/" + endpoint], timeout=30))
    if data["total_count"] != len(data["artifacts"]):
        raise ValueError("Incomplete artifact history. Inspect the release attempts.")
    return [a for a in data["artifacts"] if not a["expired"]]


def prior_attempt(tag):
    # Compare metadata only. Never unpack or execute inputs from past workflow artifacts.
    claims = artifacts(f"artifacts?name=bfl-discord-claim-{tag}&per_page=100")
    if not claims:
        return None
    claims.sort(key=lambda claim: claim["id"], reverse=True)
    previous = {"claim": claims[0]["id"]}
    for claim in claims:
        run_id = claim["workflow_run"]["id"]
        for artifact in artifacts(f"runs/{run_id}/artifacts?per_page=100"):
            match = re.fullmatch(r"bfl-discord-receipts-([1-9][0-9]*)-([a-f0-9]{64})", artifact["name"])
            if match:
                previous.update(count=int(match[1]), ids_sha256=match[2])
                return previous
    return previous


def approval_code(preview, secret, token):
    timestamp = token.partition("-")[0] if token else str(int(time.time()))
    if not timestamp.isdecimal() or not 0 <= time.time() - int(timestamp) <= 3600:
        raise ValueError("Request a new preview. Approval expires after one hour.")
    digest = hmac.new(secret.encode(), canonical([timestamp, preview]), "sha256").hexdigest()
    return f"{timestamp}-{digest}"


def output(key, value):
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as file:
        print(f"{key}={value}", file=file)


def workflow(stage, directory):
    env = os.environ
    tag = env["VERSION"]
    mode = env["DISCORD_MODE"]
    initial = env["GITHUB_EVENT_NAME"] == "push"
    if env["GITHUB_RUN_ATTEMPT"] != "1" or not RELEASE_TAG.fullmatch(tag):
        raise ValueError("Use a new manual dispatch for an existing stable or beta tag.")
    if initial:
        if env["GITHUB_REF"] != f"refs/tags/{tag}" or mode != "publish":
            raise ValueError("Only a new release tag push can publish automatically.")
    elif (env["GITHUB_EVENT_NAME"] != "workflow_dispatch"
          or env["GITHUB_REF"] != "refs/heads/main" or mode == "publish"):
        raise ValueError("Dispatch corrections or recovery only from main.")

    commit, changelog = release_source(tag, initial)
    messages = format_release(tag, changelog, fallback=initial)
    directory.mkdir(exist_ok=True)
    file = directory / "preview.json"
    prior = prior_attempt(tag) if stage == "prepare" else json.loads(file.read_bytes())["previous"]
    secret = env["DISCORD_WEBHOOK"]
    api = Webhook(secret)
    preview = plan(api, tag, commit, messages, mode, env.get("DISCORD_MESSAGE_LINK", ""), prior)
    if not initial:
        token = env.get("DISCORD_APPROVAL", "").strip()
        preview["approval"] = approval_code(preview, secret, token)
        if not token and stage == "prepare":
            file.write_bytes(json.dumps(preview, ensure_ascii=False, indent=2).encode())
            print("Review all parts in preview.json and reconcile the channel before approval.")
            return
        if not hmac.compare_digest(token.encode(), preview["approval"].encode()):
            raise ValueError("Approval does not match the current release, channel or attempt. Preview again.")
        if env.get("CHANNEL_CHECKED") != "true":
            raise ValueError("Confirm the complete channel inventory before applying.")
    if stage == "prepare":
        file.write_bytes(json.dumps(preview, ensure_ascii=False, indent=2).encode())
        output("approved", "true")
        return

    if stage != "apply" or preview != json.loads(file.read_bytes()):
        raise ValueError("Targets changed after preparation. Preview again.")
    ledger = directory / "receipts.jsonl"
    try:
        with ledger.open("x", encoding="utf-8") as stream:
            deliver(api, preview, stream)
    finally:
        # Keep the entire known prefix even if the second of several edits failed.
        ids = [p["message_id"] for p in preview["parts"] if p["message_id"]]
        for line in ledger.read_text(encoding="utf-8").splitlines():
            receipt = json.loads(line)
            if receipt["action"] == "post":
                ids.append(receipt["message_id"])
        output("receipts", f"bfl-discord-receipts-{len(ids)}-{sha256(ids)}")


if __name__ == "__main__":
    try:
        workflow(sys.argv[1], Path(os.environ["RUNNER_TEMP"]) / "bfl-discord")
    except ValueError as error:
        raise SystemExit(str(error)) from None
    except Exception:
        # Never put a webhook URL, GitHub token or raw Discord error into the log.
        raise SystemExit("Discord release step failed. Inspect the tag, channel and saved receipts.") from None
