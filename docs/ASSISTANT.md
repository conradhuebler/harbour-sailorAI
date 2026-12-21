# Assistant tools (folders, calendar, mail)

Status: 🤖 AI-generated. Not ✅ TESTED (only the maintainer may set that). Human production testing is pending.

The chat agent loop offers tools next to `web_search`/`web_fetch`. Each source is opt-in in
Settings → Assistant. Everything the assistant reads is sent to the AI provider of the chat.

## Tools

| Tool | Source | Notes |
|---|---|---|
| `folder_list`, `folder_read`, `folder_search` | folders from *Assistant folders* (device or Nextcloud) | paths relative to the folder, `..` rejected; read cut at 20 000 characters; search by file name only (60 directories, 50 hits) |
| `folder_write` | Nextcloud folders with "create files" on | never replaces a file unless `overwrite=true` (`If-None-Match: *`); not offered for device folders |
| `calendar_events`, `calendar_search` | Sailfish calendar (all synced accounts, incl. Exchange) | ISO dates; search by title/location/notes in a date range (default 90 days) |
| `calendar_create` | default calendar | only with "Allow creating events" |
| `mail_accounts`, `mail_list`, `mail_search`, `mail_read` | Sailfish mail store (all accounts) | read only: no send, delete or mark-as-read; body cut at 8 000 characters; search over sender/recipients/subject, not body |

Code: `qml/js/FolderTools.js`, `CalendarTools.js`, `MailTools.js` (tool definitions and dispatch),
`qml/components/LocalDirLister.qml`, `CalendarAccess.qml`, `MailAccess.qml`, `AccountMail.qml` (QML models behind them),
hook in `ApiAbstraction.js` (`assistantToolDefinitions`/`isAssistantTool`/`executeAssistantTool`, behind `typeof` guards).

## Settings (`Nemo.Configuration`)

`/SailorAI/assistant_folders` (JSON list: name, type `local|nextcloud`, path, server, user, app password, writeAllowed, enabled),
`/SailorAI/assistant_calendar_enabled`, `/SailorAI/assistant_calendar_write`, `/SailorAI/assistant_mail_enabled`,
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

`calendar_create`, `folder_write`, reading files of device folders, QR scan against a real Nextcloud login code, large
mailboxes (only the first 30 rows per account are read), several Nextcloud servers, models other than GLM and Gemma 4
with tool calls, the inbox lookup through the `folderType` role (added after the last run).

## Not implemented

Sending, replying, deleting or flagging mail; mail body search; attachments; editing or deleting calendar events;
writing to device folders (QML has no safe file write); contacts; login through the Sailfish accounts (`plugin/accounts`,
untracked, unused).
