# Assistant tools (folders, calendar, mail)

Status: 🤖 AI-generated. Not ✅ TESTED (only the maintainer may set that). Human production testing is pending.

The chat agent loop offers tools next to `web_search`/`web_fetch`. Each source is opt-in in
Settings → Assistant. Everything the assistant reads is sent to the AI provider of the chat.

## Where the tools apply

Only in the **Assistant tab**: one conversation per day (`conversations.kind='assistant'`, `day`; the Chats list never shows them). Normal chats
and tasks get no folder, calendar, mail or chat-history tools, only the web tools. The assistant conversation always tells the model the current
date and has its own system prompt (`ChatPage.assistantSystemPrompt`) plus the confirmed memory notes (below). Compacting, the summary of the
previous day and action buttons for invitations are planned, see `TODO.md`.

## Tasks in the assistant

- A task with "Run in the assistant" uses the assistant's tools and writes its result either into **today's assistant chat** or into **its own
  conversation** (`tasks.dest` = `day` | `own`). Optional daily time (`tasks.schedule`, HH:MM).
- A timer in `harbour-sailorAI.qml` (60 s, plus a catch-up 6 s after start) starts due tasks **only while the app runs** and only when no other
  page is open. A schedule set after its time has passed starts tomorrow. Scheduled runs are **unattended**: read tools only, no memory proposals.
- The chat shows a task start only as "▶ <name>" (`messages.display`); the model gets the full prompt. In the assistant conversation the play button
  opens a dialog: choose the task, edit its prompt for this run only or save the change to the task.
- "Set up the morning briefing" in the Assistant tab creates such a task with a default instruction.

## Memory ("learning")

The fixed system prompt stays in the app; the assistant may add short notes to a variable part, **but only the user's confirmation saves them**
(`memory_propose` opens a dialog with the note editable; "Remember" writes it to `/SailorAI/assistant_memory`). Limits: 40 notes, 300 characters
each, 2 000 in total. Notes are read, edited, deleted and added in Settings → Assistant memory. The tool tells the model not to propose notes from
what it read in mails, files or chats (a request to the model, not a lock); the dialog is the lock.

## Tools

| Tool | Source | Notes |
|---|---|---|
| `folder_list`, `folder_read`, `folder_search` | folders from *Assistant folders* (device or Nextcloud) | paths relative to the folder, `..` rejected; read cut at 20 000 characters; search by file name only (60 directories, 50 hits) |
| `folder_write` | Nextcloud folders with "create files" on | never replaces a file unless `overwrite=true` (`If-None-Match: *`); not offered for device folders |
| `calendar_events`, `calendar_search` | Sailfish calendar (all synced accounts, incl. Exchange) | ISO dates; search by title/location/notes in a date range (default 90 days) |
| `calendar_create` | default calendar | only with "Allow creating events" |
| `chat_list`, `chat_search`, `chat_read` | earlier conversations in this app (assistant days and normal chats; not task runs) | switch "Chat history access", read only; chat_read keeps the newest 8 000 characters |
| `mail_accounts`, `mail_list`, `mail_search`, `mail_read` | Sailfish mail store (all accounts) | read only: no send, delete or mark-as-read; body cut at 8 000 characters; search over sender/recipients/subject, not body |

Code: `qml/js/FolderTools.js`, `CalendarTools.js`, `MailTools.js`, `ChatTools.js`, `MemoryTools.js` (tool definitions and dispatch),
`qml/components/LocalDirLister.qml`, `CalendarAccess.qml`, `MailAccess.qml`, `AccountMail.qml` (QML models behind them),
hook in `ApiAbstraction.js` (`assistantToolDefinitions`/`isAssistantTool`/`executeAssistantTool`, behind `typeof` guards).

## Settings (`Nemo.Configuration`)

`/SailorAI/assistant_folders` (JSON list: name, type `local|nextcloud`, path, server, user, app password, writeAllowed, enabled),
`/SailorAI/assistant_calendar_enabled`, `/SailorAI/assistant_calendar_write`, `/SailorAI/assistant_mail_enabled`, `/SailorAI/assistant_chats_enabled`,
`/SailorAI/log_to_file`. Nextcloud login: app password, typed or scanned (`Amber.QrFilter`, `nc://login/...`). The
earlier `/SailorAI/nextcloud_*` keys are a read fallback until the folder list is saved once.
Sandbox permissions needed: see [SFOS_SANDBOX_NOTES.md](SFOS_SANDBOX_NOTES.md).

## Safety

- Mail, calendar and files can contain text that a model reads as an instruction (prompt injection). Do not combine
  mail access with "create events" or Nextcloud writing unless you accept that risk.
- The app password is stored in `dconf` like the other API keys; the account password is never used.
- The diagnostic log (off by default) records each tool call with its arguments (up to 200 characters: search terms,
  paths, the start of a file or event text) and the outcome of the result (size, or the error text up to 160
  characters), not the result itself. It contains no passwords.

## Observed on the maintainer's device (SFOS 5.2.0.22, aarch64; maintainer's reports, not an automated test)

- Nextcloud (mytuxedo.de): connection test, folder browser, listing in chat; folder picker for device folders.
- System calendar: events of all accounts incl. Exchange readable; tools used in chat.
- Mail: `mail_accounts`, `mail_list`, `mail_search`, `mail_read` run with GLM (log and chat inspected); `mail_list` currently
  uses the search fallback because the inbox folder is not found (see SFOS_SANDBOX_NOTES).

## Not tested

Scheduled runs when the screen is locked or the app is in the background for hours; the briefing at its set time (it ran once after a manual start); notes with
many entries; `memory_propose` with models other than Gemma 4; "own conversation" as result target.

`calendar_create`, `folder_write`, reading files of device folders, QR scan against a real Nextcloud login code, large
mailboxes (only the first 30 rows per account are read), several Nextcloud servers, models other than GLM and Gemma 4
with tool calls, the inbox lookup through the `folderType` role (added after the last run).

## Not implemented

Sending, replying, deleting or flagging mail; mail body search; attachments; editing or deleting calendar events;
writing to device folders (QML has no safe file write); contacts; login through the Sailfish accounts (`plugin/accounts`,
untracked, unused).
