# Discord announcements and recovery

**Decision, 2026-12-26.** Only a first-time stable or beta tag push can auto-announce after packaging succeeds. The [Discord job](../../.github/workflows/release.yml) runs separately. A tag replacement, manual dispatch or rerun cannot trigger an automatic repost. Keep the read-only Discord integration separate from the release webhook.

## Category colors

Starting with `v3.3.0-beta2`, the first embed holds the links, beta notice if applicable, and introduction. It stays gold for stable releases and blurple for betas. Each nonempty category gets its own embed in changelog order. Added is green, Improved is blue, Fixed is orange and Compatibility is purple. Other sections use the release color. Long sections repeat their client and category labels and keep their color across embeds and messages.

Recovery for earlier tags uses the original layout so previously confirmed parts still match. The [formatter](../../tools/bfl_discord.py) includes colors in the comparison for both resume and correction.

## Recover or correct an announcement

1. Confirm the published tag, commit, package status and authorization for the Discord change. Compare the channel with the previous run's `receipts.jsonl` and logs. Inspect the channel even after a timeout. Discord may have accepted a part whose response never arrived. The webhook can check individual messages but cannot enumerate channel history.
2. Open **Actions → Package and Release → Run workflow** on `main`. Enter the exact `release_tag` including `v` and any beta suffix. In `discord_message_link` paste **all** existing message links for that release in posting order, separated by spaces. Use `none` only with `resume` after confirming no parts exist. Stop if the sequence has a gap or duplicate.
3. Choose an operation below. Leave `approval` empty to preview. Inspect the artifact `bfl-discord-preview-<tag>` and read every part in `preview.json`. Check commit, channel, IDs, before and after text and every proposed action.
4. Only with approval, dispatch again on `main` with the same inputs. Paste the preview's `approval` code and check `channel_checked`. The code expires after one hour. Changed targets, a new attempt or a changed tag commit require a fresh preview.
5. Check every ID and the final text in Discord. Keep the receipts with the release evidence before Actions artifacts expire. For a partial failure, start at step 1 with a new dispatch. Rerunning the package job can upload files again.

| Operation | Effect |
| --- | --- |
| `correct` | Require one link per planned message. Edit only changed parts. |
| `resume` | Require each existing part to match the corresponding preview text. Post only the missing tail. |
| `append` | Explicitly approve a longer correction. Edit changed parts and post the additional tail. |
| `keep-surplus` | Explicitly leave extra older messages visible and update the remaining parts. No messages are deleted. |

## Evidence and limits

The [script](../../tools/bfl_discord.py) reads notes from the tagged commit. It verifies all target messages before writes, reserves each attempt in a tag-specific Actions artifact and rejects links that omit previously recorded IDs while that history is retained. The receipt artifact name includes the count and hash of the known IDs in order. Each JSON line records tag, commit, channel, part, returned ID, action, verification result and SHA-256 of the embed text. The text hash covers the UTF-8 compact JSON array of title, trimmed description and footer triples. A missing receipt is inconclusive.

The [offline tests](../../tools/tests/test_discord.py) cover the original stable and two-message beta output, limits, retries, corrections and interruptions. Revisit this decision if [Discord webhook confirmation](https://docs.discord.com/developers/resources/webhook), [embed limits](https://docs.discord.com/developers/resources/message#embed-limits), [rate limits](https://docs.discord.com/developers/topics/rate-limits) or [GitHub artifact metadata](https://docs.github.com/en/rest/actions/artifacts) change.
