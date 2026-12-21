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
- Compaction of long conversations (now every chat, not only the assistant) and a summary of the previous day: implemented in the working tree (see `docs/ASSISTANT.md` "Compaction"), not run against a model or on the device yet.
- Action levels: read < propose (draft reply, event suggestion in the chat) < execute with a button (accept/decline an invitation, send), the last one an extra opt-in per capability, off by default. Replies to requests without a formal invitation are drafts (proposal level).
- Separate agent calendar: the assistant reads all calendars but writes only to one calendar the user creates and selects (notebook uid).
- Interactive reply tool: buttons in the chat ("Accept", "Decline", "Add to calendar", "Do nothing"); the invitation reply API (`EmailAgent.respondToCalendarInvitation`) may need an enum QML cannot pass.
- Briefing: a system timer that starts a closed app is not checked; notification when a run finishes is not done; unattended runs have read tools only.
- Assistant memory: open: a way to propose removing or changing a note, and notes per profile once profiles exist.
- Per-account / per-calendar switches; assistant profiles (instruction, sources, model, write rights, confirmation rule).
- UX review and implementation (agent report pending), new app icon (agent pending).
- To-do list: implemented Dec 21, 2026 (fourth tab "To-dos", table `todos`, tools `todo_list/add/done/reopen`, trust model as decided; see `docs/ASSISTANT.md` "To-dos"); not run on the device or against a model. Open: check on the device: add/edit/tick off/delete by hand, due date via the date picker, the assistant adds (badge, delete button) and suggests done (Accept/Reject), a scheduled briefing creates suggested items (Accept/Dismiss), Sources row and settings switch, the tab strip with four tabs (labels shrink to fit: fr "Discussions", fi "Keskustelut"), the new table on the existing database. Existing briefing tasks keep their prompt (add the to-do sentence by hand if wanted).
- Context window, what remains (implemented Dec 21, 2026, see docs/ASSISTANT.md "Compaction"; not run on the device): (1) check on the device that the log shows reported window, manual setting, effective window and threshold per request in a normal chat, a task run and the assistant (ollama.com, GWDG with a typed window), that a small typed window (e.g. 4000) triggers a summary, that a per-model value set in the model picker (long-press → "Context window…", row suffix e.g. "4k") wins over the provider default and that clearing it restores the default, that the picker rows keep their layout (star, vision tag, suffix), and that a forced compaction + one resend happens on a real context-length error; (2) decide whether to send `options.num_ctx` to Ollama so that a local server does not silently truncate (today a local server without a `num_ctx` line in its Modelfile counts as unknown: no proactive compaction unless a window is typed in the provider dialog or for the model in the model picker); (3) verify Gemini `inputTokenLimit` and Anthropic `max_input_tokens` with a real key; (4) collect real context-length error texts of the providers and adjust `compactIsContextError`; (5) HTTP status is lost when the error body has a message (a 413 with a JSON message only matches by text).
- Cover (requested Dec 21, 2026, to be done at the end, after the chat round, context window and to-do list): bring `qml/cover/CoverPage.qml` up to date: it still shows provider and chat counts and three actions (new chat, camera, transfers); consider the new icon, the assistant (next event or today's briefing state, open to-dos), a running generation, and actions for assistant chat / new to-do. Needs a design decision first.
