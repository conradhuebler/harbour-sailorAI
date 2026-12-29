# Changelog

Changes for users, newest first. The long, technical record of what the AI built and how far each part was
checked is [AIChangelog.md](AIChangelog.md); open items are in [TODO.md](TODO.md). A release is published from
the tag `X.Y.Z` (the tag, `rpm/harbour-sailorAI.spec` and `.yaml` must have the same version), and the section
of this file with that number becomes the text of the GitHub release.

Most of what is listed here is AI-generated and was tried on one device (Jolla Phone, Sailfish OS 5.2) only
in part; see the status lines in `AIChangelog.md` and `TODO.md` before relying on a feature.

## 0.3.0 – 2026-12-30

**Update note: the database changes.** On the first start the app converts your chats once: every chat gets a
list of its messages in a new table (`chat_messages`). Nothing is deleted or changed, and the old column stays.
Copy the folder `~/.local/share/harbour/harbour-sailorAI/QML/OfflineStorage/Databases` before you install if your
chats matter to you. Going back to 0.2.x keeps old chats readable, but branches then lose the part they share with
their origin, and deleting a chat there also deletes messages its branches share.

### Chat
- **Branch from here:** long-press a message → a new chat with the messages up to that one (the messages are
  shared, not copied); "Branch of …" under the header leads back.
- **Regenerate:** long-press an answer. On the last answer it becomes a variant you can page through
  ("‹ 2/3 ›"); on an older answer the app branches and answers there. On an older answer the arrows only show
  the other variant; "Continue from this variant" branches with it.
- **Answers are saved while they are written** (every 3 seconds). After a crash or kill the answer shows as
  interrupted instead of being lost.
- **The model's thinking** is shown live above the answer, collapses to one line ("Thinking (N words)"), opens in
  a dialog, is stored with the message and is never sent back to the model. Export has a switch for it.
- **Streaming also with tools** (OpenAI-compatible, on-device and Ollama models): the answer arrives while it is
  written. One status line above the input shows what happens and for how long ("Waiting for the model… 0:42",
  "Answering… 57 words · ~3.1 tokens/s").
- A long research that ends with a tool call and no text no longer leaves an empty answer.
- The long-press menu of a message is a real menu now: a title line, grouped entries, Delete last.
- The chat list no longer jumps back to the end while you read an answer that is still growing.
- Each of your messages carries the time it was sent (instead of a clock in the system prompt), so servers can
  reuse the already processed start of a conversation.
- Landscape: all pages rotate (camera and QR scan stay portrait), forms and bubbles keep a readable width.
- Five first-use hints with Silica's hint components ("Settings → About → Help → Show hints again") and a
  "Getting started" page.

### On this device (local model)
- New provider type **"On this device"** for the local server `bmoe-server`: status (running / loading / off),
  Start and Stop from the app over systemd (needs the permission `AppLaunch` and the user unit created with
  `scripts/install-bmoe-unit.sh`), long time limits, context window from the server, and an economy mode with a
  compact system prompt and compact tool definitions. Thinking can be switched off or limited, the answer length
  is set per provider. See `docs/LOCAL_MODEL.md`.
- Stop reaches the local server (`/api/cancel`). Editing a provider no longer resets its time limit to 10 seconds,
  and a provider type changed in the edit dialog is saved.

### Assistant
- **To review** is the one place for everything that waits for your decision (proposals, suggested to-dos,
  "done" suggestions, due tasks); a line "N to review" sits under the tab strip. A decision in the chat or on that
  page is the same decision: both places follow. Origin line per row, "Dismiss all" with a countdown, "Done today".
- **Proposals as cards:** events (new, moved, deleted), notes, note changes and merges and mail drafts appear as
  a card under the answer with buttons. "Ask before changing the calendar" decides whether the assistant adds
  events directly (default) or shows a card. Scheduled runs only propose.
- **Mail drafts:** the assistant proposes a draft (new or reply, with the original quoted); "Save draft" puts it
  into the Drafts folder of the account. **The app never sends mail.**
- **Notes:** up to 200 notes; pinned notes are always in the request, the others only when they fit the message
  (budget in Settings); the assistant can search all notes; changes, removals and merges are proposals; "Audit
  notes" asks the model to find duplicates, contradictions and outdated notes.
- **The morning briefing starts by itself** in the background at its time (switch "Start in the background"),
  and the previous day is summarised at the same time. A closed app runs nothing.
- Move and delete calendar events (single events of the calendar chosen for new events only; switch "Allow
  changing and deleting events", default off).
- To-dos with an optional time and a reminder notification.
- Mail, to-do and notes tool lines show their argument; the mail search fallback with "@" is gone.

### Fixes
- The Retry button of an error bubble overlapped the next row.
- Large photos: the first send no longer freezes the screen for seconds; photos stay available for follow-up
  questions; the thumbnails in the chat decode scaled, so long chats with photos no longer get slower and slower.
- A debug level of 0 stays 0; `DebugLogger.js` is one shared file.

## 0.2.0 – 2026-12-21

The first release for Harpoon, with the personal assistant: folders (device and Nextcloud) and a calendar
chosen for new events, mail (read only), to-dos, notes and tasks with a morning briefing, notifications, the
cover, the new icon, keep-generating when you leave a chat, folder access in normal chats, photos from the camera
and a test suite (`scripts/run-tests.sh`). Details in `AIChangelog.md`.
