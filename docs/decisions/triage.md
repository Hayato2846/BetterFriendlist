# BetterFriendlist report triage

**Decision, 2026-12-26.** Discord is the conversation. GitHub tracks work that needs
a durable issue. Keep a single record for the same report. The GitHub feed in Discord
mirrors the issue. Never publish personal information, internal testing details or ticket
numbers in player release notes.

## Intake

The daily local read-only review covers the bug and feature forums, open GitHub issues
and recent updates. Use the previous report plus 36 hours of overlap. On Mondays also
check the archived inventory for changes to older reports. The installed read-only bot
does not manage forum tags or expose reactions. Never assume that archive means fixed.
When access is incomplete, report the missing scope.

For a confirmed match, store only the public link or private thread ID, issue number,
target, test, QA run and verified release in the existing local handoff scope and next
step. Recheck live sources before any external response. Do not copy a private thread
to a public issue. Keep uncertain matches separate until the reproduction agrees.

### Bug Reports · forum guidelines

~~~text
What happened, and what did you expect?
BetterFriendlist version, including any beta suffix
WoW client (Retail, Forever, Classic, Era or Anniversary), live or test realm, build if known
Game language, interface style and theme
Steps to reproduce, starting with what you opened after login or reload
Optional first Lua error and stack trace, or an anonymized screenshot
Please hide names, BattleTags, chat and private notes. Link an existing public issue if relevant.
~~~

### Feature Requests · forum guidelines

~~~text
What would you like to do in BetterFriendlist?
Where should it work, and what would make it easier?
If relevant, include the WoW client, language and interface style.
Optional public issue link or anonymized screenshot. Please hide names, BattleTags, chat and private notes.
~~~

## Forum status

Keep existing forum tags. Add these status choices to both forums if absent. Use one
status per report. Confirm the transition with the maintainer before changing a thread.

| Forum tag | German report | Evidence |
| --- | --- | --- |
| Open | Offen | New report, no confirmed resolution |
| Needs info | Rückfrage | A particular detail is needed to reproduce or decide |
| In progress | In Arbeit | Confirmed work or local fix awaiting publication |
| In beta | In Beta | Verified published beta containing the change |
| Released | Veröffentlicht | Verified stable release containing the change |
| Declined | Abgelehnt | Explicit maintainer decision |

A local draft, an implemented label or a passing simulator test alone cannot establish
publication. Review the labels and observed follow-up workload after three releases.
