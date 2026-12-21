# TODO (open items)

Restored Dec 21, 2026: this file had been overwritten by a copy of AIChangelog.md in commit cae251e (session error); rebuilt from the earlier TODO and the roadmap decisions.

## Open
- Mail: the inbox of each account is now found through the `folderType` role (log: `inbox index=0`); remove the search fallback ("@") from `AccountMail.qml` once the maintainer confirms it is never used.
- Mail: `mail_accounts` still prints an internal state string per account (diagnostic); remove once the inbox lookup is confirmed.
- Calendar/folders/mail calls are shown as plain `📁` lines in the chat; fold them like the web-tool log (`MarkdownRenderer.js`).
- Test `calendar_create` and `folder_write` on the device (with an unimportant event/file) before relying on them.
- Check which permissions are really needed (`Accounts`, `Downloads`) and remove the unnecessary ones.
- Decide about `plugin/accounts` (untracked C++ QML plugin for the Sailfish accounts): revive or delete.
- `api-abstraction-layer/src/js/DebugLogger.js` differs from `qml/js/DebugLogger.js` and has no sink; unify.
- Harbour store: `Privileged` is probably not allowed there; the app is private (decision Dec 20, 2026).
- Contacts as a source; mail body search; attachments (not started).

## Assistant roadmap (decisions of Dec 21, 2026; see the Obsidian note "SailorAI Personal Assistant")
- Done, observed working on the device: Assistant tab, one conversation per day, assistant-only tools, chat history tools, briefing task with a daily timer while the app runs, memory notes confirmed by dialog, task start with short display text.
- Compaction of long conversations and a summary of the previous day: implemented in the working tree (see `docs/ASSISTANT.md`), not run against a model or on the device yet. Follow-up: detect the model's context window where the API reports it (Ollama `/api/show`, Gemini `inputTokenLimit`, Anthropic `max_input_tokens`) and derive the threshold from it; GWDG's `/models` has no such field.
- Action levels: read < propose (draft reply, event suggestion in the chat) < execute with a button (accept/decline an invitation, send), the last one an extra opt-in per capability, off by default. Replies to requests without a formal invitation are drafts (proposal level).
- Separate agent calendar: the assistant reads all calendars but writes only to one calendar the user creates and selects (notebook uid).
- Interactive reply tool: buttons in the chat ("Accept", "Decline", "Add to calendar", "Do nothing"); the invitation reply API (`EmailAgent.respondToCalendarInvitation`) may need an enum QML cannot pass.
- Briefing: a system timer that starts a closed app is not checked; notification when a run finishes is not done; unattended runs have read tools only.
- Assistant memory: open: a way to propose removing or changing a note, and notes per profile once profiles exist.
- Per-account / per-calendar switches; assistant profiles (instruction, sources, model, write rights, confirmation rule).
- UX review and implementation (agent report pending), new app icon (agent pending).
