---
name: inbox-triage
description: "Gmail: Show only important unread mail (Claude-judged) with clickable links, turn only the ones that truly need tracking into tickets in the todo repo (~/Documents/Development/todo), then mark all fetched unread as read."
metadata:
  version: 0.22.5
  openclaw:
    category: "productivity"
    requires:
      bins:
        - gws
    cliHelp: "gws gmail +triage --help"
---

# inbox-triage

> **PREREQUISITE:** Read `../gws-shared/SKILL.md` for auth, global flags, and security rules. If missing, run `gws generate-skills` to create it.

Fetch unread mail, surface only the ones Claude judges important, and mark **all** fetched unread as read (clear the inbox).

## Usage

```bash
gws gmail +triage
```

## Flags

| Flag | Required | Default | Description |
|------|----------|---------|-------------|
| `--max` | — | 20 | Maximum messages to show (default: 20) |
| `--query` | — | — | Gmail search query (default: is:unread) |
| `--labels` | — | — | Include label names in output |

## Examples

```bash
gws gmail +triage
gws gmail +triage --max 5 --query 'from:boss'
gws gmail +triage --format json | jq '.[].subject'
gws gmail +triage --labels
```

## Workflow

1. Fetch unread mail with bodies (use `--format json` so Claude can read content for the importance judgment).
2. Claude reads each message and selects the **important** ones (see "Importance judgment" below).
3. Create tickets only for the few that pass the ticket bar (see "Ticket creation" below). Important does not mean ticket: most runs should create zero or one.
4. Report to the user in the format of "Output formatting — the report" below: tickets first (which mail caused which ticket), then other notable mail, each with a clickable Gmail link.
5. Mark **all fetched unread messages** as read — not just the important ones. The point is to clear the inbox.

## Ticket creation

Tickets live in `~/Documents/Development/todo` (Markdown + frontmatter, one file per task under `tasks/`). Before writing, read that repo's `CLAUDE.md` and follow it — the schema, `templates/task.md`, the body format (チケットの書き方: `## ゴール` / `## やること` / `## 待ち` / `## AIへの指示` / `## やったこと` / `## リンク`), and the rules for 起票の基準, 対応案, 起票時の下ごしらえ, AI起票, and the トリアージ calendar step are defined there, not here. In short:

- **Ticket bar (起票の基準 in that `CLAUDE.md`)** — create a ticket only if ALL hold: (1) real harm if the user does nothing (money, contract/procedure deadline, someone kept waiting, missed appointment); (2) it cannot be finished now by Claude or in a few minutes by the user; (3) neither a line on an existing ticket nor a calendar event is enough. Notices, terms/document revisions and "just check it" mails do not pass, even with a deadline (put the deadline on the report line instead). When in doubt, do not create: list it under 起票候補 in the report
- One matter = one ticket. Do not split it, and do not open a new ticket for leftovers of a finished one
- Message passes the bar and no ticket covers it → create `tasks/<タスク名>.md` from the template with `status: inbox`: a one-sentence `## ゴール`, only the steps the user must do themselves (login, payment, identity check, in-person, purchase, decisions) as checkboxes in `## やること` (put the dates, amounts and deadlines the step needs on that line), an empty `## AIへの指示`, and **always** the source Gmail URL (`https://mail.google.com/mail/u/0/#all/<message_id>`) at the top of `## リンク`. Add `### 案` under `## やること` only when the user has to choose between options
- Split the work at creation time: do everything Claude can do right away (research, checking primary sources, extracting facts, drafting text, calendar entries) and record the result as one line in `## やったこと` — never leave such steps as tasks. Sending mail/messages/forms and irreversible changes wait for approval: write the exact text in `### 案`. Claude work that must wait for a date or a decision goes under `### AI がやること` inside `## やること`
- Message relates to an existing ticket (grep `tasks/` for the service or sender) → add one line to that ticket's `## やったこと` (`- YYYY-MM-DD: <fact>`) and **the source Gmail URL** to its `## リンク` instead; update `## やること` / `## 待ち` if the next step changed
- Keep ticket text terse: about 30 lines at most, one fact per line, conclusions only, no narration. Do not copy mail bodies, summaries or background into the ticket — the mail is the source, so link it. A fact that another ticket already holds is linked with `[[チケット名]]`, not repeated
- Ticket has `due` → add an all-day event `【期限】<タスク名>` to Google Calendar
- Security alerts that look like the user's own routine logins and messages needing no action → no ticket
- Newsletters / promotional senders → no ticket. List the senders on one line in the report as unsubscribe candidates (name + source Gmail link). Never click unsubscribe links
- Spam / phishing suspects → no ticket. Mention in the report only when it needs attention (e.g. a convincing phishing mail). Do not mark as spam during the triage itself
- Commit in the todo repo per its Git rules (`add: <タスク名>` / `update: <タスク名>`)

For accounts other than main (see `scripts/gws-account.sh list`), build the Gmail URL as `https://mail.google.com/mail/?authuser=<email>#all/<message_id>` so it opens in the right account, and note the account alias in the ticket.

If the todo repo does not exist, skip this step and only report.

This skill covers Gmail only. For the full triage (archive, `ai_doing` processing, GitHub notifications, calendar invites), ask "トリアージして" inside the todo repo.

## Importance judgment

Claude decides importance from message content. Treat these as important by default:

- Direct requests / questions addressed to the user (work, scheduling, decisions)
- Calendar / meeting invites and changes
- Security alerts, account-lockout, 2FA, password-reset, suspicious-login notices
- Payment failures, billing issues, deadline reminders with concrete dates
- Replies in threads the user started or is actively participating in
- Anything from a real person (not noreply / no-reply / donotreply senders)

Treat these as **not** important and skip surfacing them (but still mark as read):

- Marketing, newsletters, product announcements, promotional offers
- Social network notifications (likes, follows, recommendations)
- Receipts and order confirmations with no action required
- Automated digests, status reports, "weekly summary" mail
- Anything in `category:promotions` / `category:social` / `category:updates` / `category:forums` unless it clearly contains an action item

If a message is borderline, prefer surfacing it in the report. This applies to the report only: a borderline message never gets a ticket.

## Output formatting — the report

Write the report in Japanese and keep it short: one line per item, conclusions only. No background, no account of how the judgment was made, no list of what was skipped.

Order:

1. **One summary line**: how many unread were fetched (per account) and that they are now read.
2. **チケット** — every ticket created or updated in this run, one line each, saying **which mail caused it and what the user has to do**:
   `- 起票|追記: <チケット名> ← <送信元>「<件名の要点>」。<次にやること・期限> — [メール](<Gmail URL>)`
   Write the ticket as its full path on first mention. If no ticket was touched, write `チケット: なし`.
3. **起票候補** — mails that need some action but did not pass the ticket bar or were borderline. One line each: `- <送信元>「<件名の要点>」。<やること・期限> — [メール](<Gmail URL>)`. Omit when empty.
4. **そのほか** — only mails the user should know about but that got no ticket (money actually moving, security alerts that do not look like the user's own activity, replies from real people). One line each with the Gmail link, plus why no ticket in a few words if not obvious. Omit the section when empty.
5. **購読解除の候補** — one line listing the senders with links. Omit when empty.

Do not report: card usage notices, the user's own login notices, domain renewal notices, service / spec change announcements, promotional mail already handled by a filter. They are only marked as read.

Every mail mentioned gets a clickable Gmail link — never a bare message ID:

```
https://mail.google.com/mail/u/0/#all/<message_id>
```

Example:

```markdown
未読 12件（main 9 / billion 3）を確認し、すべて既読にしました。

**チケット**
- 起票: /Users/…/todo/tasks/パスポートの申請不備を直す.md ← マイナポータル「申請に不備があります」。12/20 までに写真を再提出 — [メール](https://mail.google.com/mail/u/0/#all/MESSAGE_ID_1)

**起票候補**
- 歯科医院「定期検診のご案内」。予約するなら電話 — [メール](https://mail.google.com/mail/u/0/#all/MESSAGE_ID_2)

**そのほか**
- bitbank 入金完了 50,000円（billion） — [メール](https://mail.google.com/mail/?authuser=…#all/MESSAGE_ID_3)

**購読解除の候補**: [Binance](https://mail.google.com/mail/u/0/#all/MESSAGE_ID_4)
```

## Post-triage: Mark as Read

After surfacing the important ones, mark **every fetched unread message** (important and not) as read using `batchModify`. The whole point of this skill is to clear the unread state so the inbox stays empty.

```bash
gws gmail users messages batchModify \
--params '{"userId":"me"}' \
--json '{"ids":["<id1>","<id2>",...],"removeLabelIds":["UNREAD"]}'
```

Pass **all** IDs returned by the initial fetch, not only the ones surfaced to the user. The message IDs are available in the `id` column / field of the triage output.

Skip this step only when the query was explicitly non-default (e.g. `from:foo`, `is:important`) — those are read-only views, not triage runs. Ask if unsure.

## Tips

- Defaults to table output format.
- For JSON post-processing, pair `--format json` with `jq` to extract `id` and build URLs in bulk.

## See Also

- [gws-shared](../gws-shared/SKILL.md) — Global flags and auth
- [gws-gmail](../gws-gmail/SKILL.md) — All send, read, and manage email commands
