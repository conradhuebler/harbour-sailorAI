# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

SailorAI is a modern Sailfish OS application that provides an AI chat interface supporting multiple LLM providers with real-time streaming capabilities. The app is built using Qt Quick/QML with a pure JavaScript API layer.

## AI-Generated Content Policy (as in curcuma)

- Status labels: 🤖 AI-generated, ⚙️ machine-tested, 👁️ human-reviewed, ✅ TESTED / ✅ APPROVED. **Only the maintainer sets ✅ and 👁️; the AI never writes ✅ on its own work.**
- A feature working on the maintainer's device is an observation, not a test result: say what was tried, what was **not** tried and what is **not implemented** (see [docs/ASSISTANT.md](docs/ASSISTANT.md) as the template). When in doubt, add a caveat.
- New features get a short doc under `docs/`, a link from here, a line in `README.md` and one line in `AIChangelog.md` (newest first); open items go to `TODO.md`.
- Show proof of completion (log lines, file diffs), do not just assert it. Do not use `git add -A` blindly.

## General Instructions

- Each source code dir has a CLAUDE.md with basic information of the code and logic
- **Keep CLAUDE.md files concise and focused** - avoid verbose descriptions and redundant information
- Tasks corresponding to code must be placed in the correct CLAUDE.md file
- Each CLAUDE.md has a variable part (short-term info, bugs) and preserved part (permanent knowledge)
- **Instructions blocks** contain operator-defined future tasks and visions for code development
- Only include information important for ALL subdirectories in main CLAUDE.md
- Preserve new knowledge from conversations but keep it brief
- Always suggest improvements to existing code
- Mark new functions as "Claude Generated" for traceability
- Implement comprehensive error handling and logging 

#### Copyright and File Headers
- **Copyright ownership**: All copyright remains with Conrad Hübler as AI instructor
- **Year updates**: Always update copyright year to current year when modifying files
- **Claude contributions**: Mark Claude-generated code sections but copyright stays with Conrad
- **Format**: `Copyright (C) 2024 - 2025 Conrad Hübler <Conrad.Huebler@gmx.net>`
- **AI acknowledgment**: Add Claude contribution notes in code comments, not copyright headers

## Architecture

### Frontend (QML)
- **harbour-sailorAI.qml**: Main application window
- **pages/ChatPage.qml**: Core chat interface with real-time streaming, conversation management, SQLite persistence, provider/model selection. Also the task-run target (see Tasks below): `taskId`/`autoSendText`/`taskWebSearch`/`taskAutoWebFetch` properties. Input row: attach, task (assistant only), send/stop; `stopGeneration()` aborts the running answer via a per-generation cancel token (`LLMApi.newCancelToken`/`cancelGeneration`, `options.cancelToken` in `ApiAbstraction`) and keeps the text received so far. **Never pushed by URL**: always `app.openChat(props[, {replaceAbove}])` (see "Keep generating" below); a page left during an answer keeps generating off the stack
  - History sent to the model: `buildApiHistory()` (text) + `attachHistoryImages()`: the first image of the latest user message with images, if within the last 6 history entries (`LLMApi.historyImagePick` in Compaction.js), is re-encoded/downscaled and set as `history[i].images`; `ApiAbstraction` (`_nativeHistoryMessages`, `_buildToolLoopRequest`) turns it into the provider's image block. Details: docs/ASSISTANT.md "Photos in follow-up messages"
  - Message menu: the delegate's `menu: Component { ContextMenu … }` (Silica's `ListItem` mechanism; open it with `messageItem.openMenu()`, never `ContextMenu.open()`: the row does not grow then and the menu covers the text). It is destroyed when it closes, so anything that runs later (remorse) lives in a function of the delegate. In the delegate read `shownRow`/`shownMessage` for what the bubble shows (a viewed variant, `js/VariantView.js`) and `model` for the chat. Follow the end of the list with `chatView.followEnd()`. Details: docs/CHAT_MODEL.md
- **pages/ChatOptionsPage.qml**: Chat options from the chat's pulley — web search, auto-fetch, Markdown, date/time as labelled switches, and in normal chats **Folder access** (per chat, default off, all or selected assistant folders, stored in `conversations.folder_access`; indicator line above the input); state and setters stay in ChatPage (`setWebSearch`, `setFolderAccess` etc.). See docs/ASSISTANT.md "Folders in normal chats"
- **pages/ConversationListPage.qml**: The tab **host** (initialPage). Holds the shared plumbing — cover stats, photo/share actions, timers, `newConversation()`, `displayConversationName()`/`sectionLabel()`/`formatConversationTimespan()` — and hosts a `TabHeader` + `SlideshowView` with three tabs (Chats, Assistant, To-dos). `showTab(tab)` takes an index or `"chats"|"assistant"|"todos"`; `openTasks()` pushes `TasksPage` (also D-Bus `openPage("tasks")`). Keeps a `loadConversations()` shim forwarding to `chatsTab` (ChatPage's duck-typed `pageStack.previousPage.loadConversations` check never fires, because Silica's `previousPage` is a function; the list reloads when the host becomes active). `chatsTab`/`assistantTab`/`todoTab` are set by the Loaders' `onLoaded`
- **pages/ChatsTab.qml**: Chats tab content (root `Item`, not a Page). The conversation list + New Chat/Describe/Translate actions + its own pulley (Settings / Tasks / Show only task runs ↔ Show all chats / New chat with model…; About lives in Settings). Runs of normal tasks are ordinary rows with a small "Task: <name>" label; the "only task runs" filter is a non-persisted view filter applied client-side. Reaches host helpers via `hostPage`; exposes `count` (shown rows) and `totalCount` (all rows, read by the cover)
- **pages/TasksPage.qml**: The Tasks page (a `Page`; replaced the Tasks tab). All task templates, assistant tasks first (schedule, "Due now", result target), one-tap Run `IconButton` per row (a due task run by hand counts as today's scheduled run), tap opens `TaskRunsPage`, long-press Edit/Delete, pulley New task / New assistant task. Opened from the Chats and Assistant pulleys, the Assistant tab's "Tasks (N)" row and the chat's task list (`TaskPickerPage` pulley "Manage tasks")
- **pages/TodoTab.qml**: To-dos tab (root `Item`): sections Suggested / Open / Done, tick-off circle per row, Accept/Reject for the assistant's suggestions; edit in **dialogs/TodoEditDialog.qml** (title, due date via `DatePickerDialog`, notes). Table `todos` in `SimpleDatabase.qml`; assistant tools in **js/TodoTools.js** (the assistant adds, optionally with `due_time`, in unattended runs only as `proposed`, and may only *suggest* done). See `docs/ASSISTANT.md` "To-dos"
- **pages/TaskEditPage.qml**: Create/edit a task (`Dialog`) — name, prompt `TextArea`, model via `ModelPickerPage`, tri-state web-search/auto-fetch ComboBoxes; for an assistant task with a daily time the switch "Start in the background" (`taskBackground`, default on)
- **pages/TaskRunsPage.qml**: One task's run history; pulley Run now / Edit task
- **pages/ReviewPage.qml**: "To review", the **action dashboard**: one row per item of `app.pendingActions()` (harbour-sailorAI.qml), the single aggregation of what waits for the user (event and note proposals, note changes and mail drafts shown as the chat's card, suggested to-dos, "done" suggestions, due assistant tasks; ordered by `js/ReviewLogic.js`) — also the only source of the cover's "actions required" count and the Assistant tab's "%n to review" row. Sections with counts, an origin line per row (tap → `app.openConversation(conversationId, messageId)` → `app.openChat` + `ChatPage.showMessage`), pulley "Dismiss all …" (remorse; never a bulk accept), "Done today" (last 5 decisions, read from the tables). **One function per decision, all in harbour-sailorAI.qml** (`acceptProposal`/`editProposal`/`dismissProposal`, `acceptTodoSuggestion`/`dismissTodoSuggestion`/`acceptTodoDone`/`rejectTodoDone`, `runTaskNow`): chat cards, TodoTab, the task pages and this page call only these, and every place refreshes from `proposalDataChanged` / `todoDataChanged` / `dueTaskIds` (static check "decisions only via the app" in the suite). A new kind is added in `pendingActions()` + `ReviewLogic.KIND_ORDER` + its section/buttons here. See docs/ASSISTANT.md "To review: the action dashboard"
- **pages/SettingsPage.qml**: Providers and the model for new chats; below, one row per sub-page with a line of state: **pages/ChatSettingsPage.qml** (answer language, date/time, compaction switch, photo actions, image size), **pages/WebToolsSettingsPage.qml** (backend order, keys, iteration cap), **pages/AssistantSettingsPage.qml** (assistant sources, notes, previous-day summary; also opened from the Assistant tab's Sources row), **pages/DiagnosticsSettingsPage.qml** (debug level, log file), About. Opening Settings still materializes the default web-tool order (`ensureWebToolOrder`)
- **pages/ModelPickerPage.qml**: The single model/provider selector (model-first, cross-provider). Cross-provider favorites sit flat at the top; below, one Silica `ExpandingSection` per provider holds its full model list, loaded lazily on expand (`ExpandingSectionGroup` = one open at a time). Searching hides the accordion and lists all hits flat. Per-row favorite star; long-press menu "Context window…" (per-model override of the provider default, `dialogs/ContextWindowDialog.qml`, shown as a row suffix like "200k") and, for Ollama, vision tagging. `mode: "pick"` emits `modelSelected(aliasId, model)` then pops; `mode: "curate"` (+ `aliasFilter`) shows one provider flat and toggles favorites in place. Callers set `headerTitle` so the purpose is visible (chat / new-chat default / photo default / favorites).
  - The `SearchField` must stay a **static child of the page Column**, never inside a view's `header:` — a model rebuild recreates the header item, which drops focus and closes the keyboard mid-word. Typing is debounced (250 ms) into `activeQuery`.
  - Favorite/vision/context-window state in rows is bound via the `dataRevision` counter, since plain function calls are not reactive. Toggling bumps it instead of rebuilding, so rows never move under the finger.
- **pages/AssistantFoldersPage.qml**, **dialogs/FolderEditDialog.qml**, **pages/NextcloudFolderPage.qml**, **pages/NextcloudQrScanPage.qml**: Settings → *Folders* (device or Nextcloud folders the assistant may read; login by app password or QR; "Add device folder" opens the system folder picker directly). Details: [docs/ASSISTANT.md](docs/ASSISTANT.md)
- **components/ProposalCard.qml** (generic card: heading, title, detail lines, state line, buttons), **components/ProposalView.qml** (one `proposals` row as a card, kinds `event`/`event_update`/`event_delete`/`note`/`note_update`/`note_remove`/`note_merge`/`mail_draft`; buttons call `app.acceptProposal/editProposal/dismissProposal` in harbour-sailorAI.qml), **dialogs/ProposalEventDialog.qml** ("Change"), **js/Proposals.js** (accept with re-check + atomic claim, dismiss, change, review rows; note cards: `acceptNoteProposal`/`updateNoteProposal`; `Qt.include`d into LLMApi.js after CalendarTools.js): proposal cards under bot messages in ChatPage (linked by `message_id` when the bot message is saved; `liveProposalIds` under the streaming bubble) and on ReviewPage. Setting "Ask before adding events" (`/SailorAI/assistant_calendar_ask`, default off) makes `calendar_create` only propose; unattended runs always propose. See `docs/ASSISTANT.md` "Action levels and proposal cards"
- **components/LocalDirLister.qml**, **CalendarAccess.qml**, **MailAccess.qml**, **AccountMail.qml**: QML models behind the folder, calendar and mail tools (device quirks in [docs/SFOS_SANDBOX_NOTES.md](docs/SFOS_SANDBOX_NOTES.md))
- **Mail drafts** (Dec 23, 2026; files MailTools.js, Proposals.js, MailDraftWriter.qml, MailDraftEditDialog.qml): tool `mail_draft` (MailTools.js: `mailDraftCheck`, reply prefill via `MailAccess.read`, `mailDraftPayload`) only stores a `mail_draft` proposal; "Save draft" → `Proposals.js acceptMailDraftProposal` → **components/MailDraftWriter.qml** (`app` Loader while mail access is on; Nemo.Email `EmailMessage.saveDraft()` into the account's Drafts folder, refuses an account without one); Edit → **dialogs/MailDraftEditDialog.qml** (also "Open in Mail" = mailto:, "Copy"); dashboard kind `proposal-mail`. **The app never calls `send()`**. See docs/ASSISTANT.md "Mail drafts"
- **Changing/deleting events**: `calendar_update`/`calendar_delete` (CalendarTools.js) and `CalendarAccess.update`/`remove` act only on single, writable events of the calendar chosen for new events; switch `/SailorAI/assistant_calendar_modify` (default off), card vs direct by `/SailorAI/assistant_calendar_ask`; cards = proposal kinds `event_update`/`event_delete` (`Proposals.js acceptProposalAny`). Recurring events are always refused. See [docs/ASSISTANT.md](docs/ASSISTANT.md) "Changing and deleting events"
- **pages/CalendarPickerPage.qml**, **components/CalendarNotebooks.qml**: Settings → Assistant → "Calendar for new events" (`/SailorAI/assistant_calendar_write_notebook`, notebook uid): the assistant reads all calendars but `calendar_create` writes only into this one, refuses otherwise, never the default calendar. See docs/ASSISTANT.md "Calendar for new events"
- **pages/AssistantTab.qml**, **pages/AssistantMemoryPage.qml**, **dialogs/MemoryEditDialog.qml**, **pages/TaskPickerPage.qml**, **dialogs/TaskRunDialog.qml**: the Assistant tab (one conversation per day, one "Tasks (N)" row for the assistant tasks with their schedule or "%n due now", leading to `TasksPage`; briefing setup), the notes, and the task start in an assistant chat (list page: tap runs; the dialog edits the prompt once or for good); assistant behaviour: [docs/ASSISTANT.md](docs/ASSISTANT.md)
- **components/NotificationService.qml**, **MailWatcher.qml**, **js/MailWatch.js**, **pages/NotificationSettingsPage.qml**, **pages/MailWatchPage.qml**: system notifications (own events, mail rules, optional model rating of new mail), background wake via `Nemo.KeepAlive` created with `Qt.createQmlObject` in `harbour-sailorAI.qml` (a missing module must not stop the app), D-Bus `openPage(name)` for notification taps; all off by default. See `docs/ASSISTANT.md` "Notifications"
- **components/PartialSaver.qml**: stores an answer while it is written; `ChatPage.beginAnswerRow` / `finalizeStreamingMessage` / `dropAnswerRow` are the only places that begin and end an answer bubble (docs/CHAT_MODEL.md)
- **components/ChatPageRegistry.qml**: "keep generating" registry behind `app.openChat` / `liveChatPage` / `isChatGenerating` / `cancelChat` / `stopAllGenerations` / `chatPagesRevision` (see "Keep generating" below)
- **components/LogFile.qml**: diagnostic log (Settings → Diagnostics → Write log file) in a `LocalStorage` database; read with `scripts/read-device-log.sh`
- **components/AppHint.qml**, **js/Hints.js**, **pages/GettingStartedPage.qml**: first-use hints and the "Getting started" list (see "Hints" below)
- **dialogs/AddProviderAliasDialog.qml**: Create new provider configurations
- **dialogs/ThinkingDialog.qml**: what the model thought (selectable, copy), opened from the line "🧠 Thinking (N words)" above an answer; see "Thinking"
- **dialogs/ExportDialog.qml**: Export conversation as Markdown or plain text (copy / share via Sailfish.Pickers.SharePage)
- **cover/CoverPage.qml**: App cover. Shows the icon; while any ChatPage generates (`app.generating`, a counter each ChatPage keeps via `_syncAppGenerating`) a busy indicator + "Answer running"; otherwise a highlighted "%n action(s) required" line (`app.pendingActions().length`, same rows as ReviewPage), then open to-dos (`todoCounts`, hidden when 0 or the to-do switch is off), chats, and today's next timed event (own `CalendarAccess` via Loader, only with `/SailorAI/assistant_calendar_enabled`, cached 5 min). Reads data only on `status === Cover.Active` (and when an answer ends while shown); no timers, no network. Actions New chat / Assistant / New to-do (replaced by Review → `openReview()` = ReviewPage over the Assistant tab while actions are required) go through `app.runCoverAction()` → pop to the tab host → `newConversation()` / `openTodayAssistant()` / `startNewTodo()`. While an answer runs, the third action is Stop (`app.stopAllGenerations()`, app stays in the background)

### Backend (JavaScript)
- **js/LLMApi.js**: QML facade over the API abstraction layer — the only LLM entry point for QML. Holds the ApiAbstraction singleton + embedded provider config (`_apiConfig`), plus QML-specific helpers (image base64 encoding, per-session web-tool override, Ollama account check). Pulls DebugLogger/ConfigLoader/EndpointBuilder/AliasManager/ApiAbstraction into one scope via `Qt.include` (so some AliasManager functions like `isModelVisionCapable` are callable as `LLMApi.*` without a wrapper — never add a same-name wrapper, it would recurse)
- **js/DebugLogger.js**: Comprehensive logging system with configurable levels (None, Normal, Info, Verbose); identical copy in `api-abstraction-layer/src/js/` (checked by `scripts/run-tests.sh`), optional log-file sink. Read the stored level with `DebugLogger.parseDebugLevel(value)` (0 stays 0; never `parseInt(value) || 1`)
- **components/SimpleDatabase.qml**: The real SQLite backend (`app.database`) via QtQuick.LocalStorage — conversations, messages, tasks. Schema bootstraps idempotently on every start (`CREATE TABLE IF NOT EXISTS` + try/catch `ALTER TABLE ADD COLUMN`); there is no version bump
- **js/FolderTools.js**, **js/CalendarTools.js**, **js/MailTools.js**, **js/ChatTools.js**, **js/MemoryTools.js**: assistant tools for the agent loop (`folder_*`, `calendar_*`, `mail_*`, `chat_*`, `memory_propose`; `memory_propose` only stores a proposal row of kind `note`, never writes a note, also offered unattended; `memory_search` reads all notes; `memory_update`/`memory_remove` only store change proposals; `memoryAddNote` is the one append rule for the notes page and the card's Save; notes are `{id,text,pinned,created,updated,added}`, old strings/objects read by `parseMemory` and rewritten by `memorySerialize`; limits 200 notes, 500 characters, storage cap 60 000); entry points `assistantToolDefinitions`/`isAssistantTool`/`executeAssistantTool`, hooked into `ApiAbstraction.js` behind `typeof` guards; ChatPage passes `options.assistant`. A normal chat with Folder access passes `{foldersOnly: true, folders, localList}` instead: then only `folder_*` tools are offered and every other assistant tool is refused in `executeAssistantTool`. Tool list, settings keys, safety: [docs/ASSISTANT.md](docs/ASSISTANT.md)
- **js/MemorySelect.js**: pure note selection per assistant request (`selectNotes`: pinned up to 60 % of the budget, word overlap with message + title + last answer, recency fallback 25 %), `memorySearchNotes` for `memory_search`, and the opt-in model pick (`memoryPickRequest`/`memoryParsePickedIds`; `ChatPage.ensureMemoryPick`, 15 s, any failure → rules). `Qt.include`d into LLMApi.js. Keys `/SailorAI/assistant_memory_budget` (default 2000, 500..8000), `/SailorAI/assistant_memory_model_select` (default off). See docs/ASSISTANT.md "Memory"
- **js/MemoryAudit.js** + **components/NoteAuditJob.qml** (`app.noteAudit`): the note audit, started only from Settings → Assistant → Notes after a cost dialog (`dialogs/NoteAuditDialog.qml`): chunks of 60 notes to the new-chat model, 60 s per request, Stop, defensive JSON parser; findings become proposal kinds `note_update` / `note_remove` / `note_merge` (the first two also from the tools `memory_update` / `memory_remove`; built by `MemoryTools.js memoryChangeProposal`, accepted by `Proposals.js acceptNoteChangeProposal`: stale check, one write). Prompt note lines carry their id (`- [<id>] text`). Nothing changes without a tap. See docs/ASSISTANT.md "Memory"
- **js/Compaction.js**: pure logic for compacting long conversations in every chat (token estimate chars/4, tool-marker stripping, split into summary + recent window, summary request texts, context-window parsing, effective window = min(reported, manual) with manual = the model's own `modelContextWindows` entry, else the provider default `contextWindow`, threshold 90 %, context-length error detection, switch migration); `Qt.include`d into LLMApi.js (`LLMApi.compact*`). Driven by `ChatPage.generateWithPreparation` (all chats; previous-day summary assistant only); see docs/ASSISTANT.md "Compaction"
- **js/LocalModel.js** + **components/LocalServerStatus.qml**, **LocalServerLabel.qml**, **LocalServerSettings.qml**, **SystemdUserUnit.qml**: the on-device server (provider type `local`): state polling, start/stop over D-Bus (permission `AppLaunch`), time limits, economy mode (compact tools via `localCompactTools`, `localSystemPrompt`, sticky `localPlan`). **In economy mode the start of a request must not change between rounds**: nothing time- or message-dependent in the system prompt or the tools. Alias options (`economyMode`, `economyTools`, `serverUnit`, `thinkingMode` off/limited/free, `thinkingBudget` 512, `maxAnswerTokens` 4096) and the health rule are in AliasManager.js; thinking and `max_tokens` go into **every** request to the alias through `ApiAbstraction.js _applyLocalOptions` only (a refused field is dropped for the app run; only thinking until the limit → `THINKING_LIMIT_ERROR`, text in `ChatPage.errorText`; test `local_thinking_test.qml`); ChatPage reads them as `localOptions`. Use `LLMApi.aliasIsReady` / `aliasCanListModels` instead of testing `api_key`, and `LLMApi.requestTimeoutMs` for the app's own requests. See [docs/LOCAL_MODEL.md](docs/LOCAL_MODEL.md)
- **js/GenerationStatus.js** + **components/GenerationStatus.qml**: status line of a running answer, see "Streaming in the tool loop"
- **js/ThinkingText.js**: limit, live tail and word count of the thinking (`.pragma library`), see "Thinking"
- **js/ReviewLogic.js**: pure rules of the action dashboard (`.pragma library`): `withOrigin`/`orderRows` (used by `app.pendingActions()`), `sectionCounts`, `bulkDismissIds`, `originOf`, `doneToday`, `dayStart`; tested by `tests/qml/review_test.qml`
- **js/TaskRunner.js**: Single home for the task-run contract (`conversationId: 0` + provider in the props object + `autoSendText`), used by the scheduler and by `app.runTaskNow(task)` (harbour-sailorAI.qml: the one "Run now" of TasksPage, TaskRunsPage and ReviewPage, with the provider check and the due-task bookkeeping); `runTask(app, db, task, unattended[, options])` opens the page through `app.openChat(props, options)` and returns it (`{ background: true }`: made, not pushed)
- **js/TaskScheduling.js**: pure scheduler rule `decide(state)` → start in the open chat / open in front / start in the background / wait / skip, `backgroundOn(task)` (NULL = on), failure counter of the day; used by `runDueAssistantTasks()` in `harbour-sailorAI.qml`, tested in `tests/qml/task_scheduling_test.qml`
- **js/ExportFunctions.js**: Conversation formatting for Markdown / plain text export

### Key Components
- **Provider Alias System**: Dynamic provider configurations with custom names, URLs, API keys, and favorite models
- **Real-time Streaming**: Server-Sent Events processing for OpenAI-compatible, Anthropic, and Ollama providers
- **Database**: SQLite via QtQuick.LocalStorage for conversations and messages with timestamps
- **Configuration**: Nemo.Configuration for persistent settings (provider aliases, debug level, last selection)
- **Provider Support**: 
  - ✅ **OpenAI Compatible** (ChatGPT) - with streaming
  - ✅ **Anthropic Claude** - with streaming
  - ✅ **Google Gemini** - instant response (no streaming)
  - ✅ **Ollama Local** - with streaming
  - 🤖 **On this device (bmoe-server)**, type `local` - with streaming, no key, not run on a device yet: [docs/LOCAL_MODEL.md](docs/LOCAL_MODEL.md)
- **Web Tools**: Optional `web_search` / `web_fetch` tools backed by **Ollama Cloud** or **Jina AI**, configured **globally** (Settings → Web tools) and usable with any chat provider — no Ollama provider alias required
- **UI Features**: Live streaming responses, persistent provider/model selection, conversation history, message timestamps, copy functionality, retry mechanism, comprehensive error handling

## Releases and versions

A release is made by pushing a tag `X.Y.Z` (`.github/workflows/release.yml`, no build on a normal push). The tag, `Version:` in `rpm/harbour-sailorAI.spec` and `.yaml` and the version in `qml/pages/AboutPage.qml` must be the same, and `CHANGELOG.md` (for users; the long AI record is `AIChangelog.md`) needs a section `## X.Y.Z – date`, which becomes the text of the release; `scripts/run-tests.sh` checks all of it ("version consistency"). A change of the database structure raises the minor version (0.3.0).

## Building without the SDK

`scripts/build-rpm.sh` builds the noarch RPM with plain `rpmbuild` + `lrelease6` (output `rpm-out/noarch/`; Qt Creator/SDK builds also work). Install with `devel-su rpm -U --replacepkgs --force <rpm>` and close the app completely before testing. Details: [docs/SFOS_SANDBOX_NOTES.md](docs/SFOS_SANDBOX_NOTES.md).

## Tests

Run `scripts/run-tests.sh` before every RPM build (or `RUN_TESTS=1 scripts/build-rpm.sh`) and report its summary lines; a new feature's headless tests go into `tests/` and the runner, not the scratchpad. It checks duplicate QML members (`tests/dupscan.py`), syntax, translations, the shared JS copies, known regressions, and runs the JS/logic tests and the photo-resize test headless in `qml6`. Pages and dialogs (Silica) are not covered: they still need the device. Details and the not-covered list: [tests/README.md](tests/README.md).

## Dependencies

### Runtime Requirements
- sailfishsilica-qt5 >= 0.10.9
- libsailfishapp-launcher
- Nemo.Configuration (for persistent settings)

### Build Requirements
- Qt5Core, Qt5Qml, Qt5Quick
- sailfishapp >= 1.0.3
- desktop-file-utils

## Configuration

The application uses Nemo.Configuration for persistent settings:
- **Provider Aliases**: `/SailorAI/provider_aliases` - JSON of all configured provider aliases
- **Debug Level**: `/SailorAI/debug_level` - Current debug logging level (0-3)
- **Last Selection**: `/SailorAI/last_selected_alias` and `/SailorAI/last_selected_model` - User's last choice
- **Date/Time in System Prompt**: `/SailorAI/include_date_time_in_system_prompt` - Opt-in to prepend the current date/time to the system prompt
- **Web Tools (global, decoupled from chat provider)**: `/SailorAI/web_tool_order` — JSON priority/fallback list of backends with **independent per-capability flags**, e.g. `[{"provider":"ollama","search":true,"fetch":true},{"provider":"jina","search":true,"fetch":true}]`. Both Ollama Cloud and Jina AI support both capabilities (Jina: `s.jina.ai` search, `r.jina.ai` fetch). `executeToolCall`/`_resolveWebToolBackends(resolved, name)` build the list of backends enabled for that capability and fall back to the next on error; `_buildOllamaTools` only offers a tool when a capable backend exists. Reorder UX in Settings uses the vendored **Opal.DragDrop** module (`qml/modules/Opal/DragDrop`, GPL-3.0, relative-imported); tapping a row opens `dialogs/WebToolBackendDialog.qml` (search/fetch switches + API key). Keys/cap: `/SailorAI/ollama_web_api_key`, `/SailorAI/jina_api_key`, `/SailorAI/max_tool_iter`. Global chat toggles: `/SailorAI/web_search_enabled`, `/SailorAI/auto_web_fetch` — the web-search / auto-fetch switches on the chat's options page (`ChatOptionsPage`) write these **global** keys directly (there is no per-session override; only Markdown has one). A **task run** (or an assistant day opened by a task with its own web setting) overrides them locally via ChatPage's `taskWebSearch`/`taskAutoWebFetch` so it never rewrites the user's global defaults. **No implicit backend**: a capability flag counts only when explicitly `true`, and an unset/invalid `web_tool_order` means no backends (legacy `/SailorAI/web_tool_provider` and the `{enabled}` entry shape were removed — a disabled backend is never used as fallback). Opening Settings (or Settings → Web tools) once materializes the default order. The Ollama backend calls `https://ollama.com/api/web_search` directly with the global bearer token; no Ollama provider alias is needed. The **agent loop is provider-agnostic** (`_generateWithTools` + `_buildToolLoopRequest`/`_parseToolLoopResponse` keyed by `_toolDialect`): web tools work with OpenAI-compatible, Anthropic, Gemini and Ollama chat models (any model that supports function calling), not just Ollama.

## Key Files for Modifications

### Core Chat Interface
- **pages/ChatPage.qml:177-277**: Main chat generation logic with streaming support
- **pages/ChatPage.qml:156-159**: Provider streaming capability detection
- **pages/ChatPage.qml:50-90**: Provider/model selection persistence functions

### Provider Management  
- **js/LLMApi.js** (`_apiConfig`): embedded provider type definitions - add new providers here
- **js/ApiAbstraction.js** (`generate`/`generateWithImages`): main generation with streaming logic
- **js/ApiAbstraction.js** (`processStreamChunk`): Server-Sent Events processing for streaming
- **js/AliasManager.js**: provider alias management (CRUD, resolve, favorites, vision tags, `sortModelsByFavorites`)

### UI Components
See the Frontend (QML) list above for the per-file breakdown.

### Database & Settings
- **pages/ChatPage.qml:90-102**: Message saving to SQLite database
- **pages/SettingsPage.qml:25-55**: Configuration persistence setup

## Translation Support

Translation files are in the `translations/` directory using Qt's `.ts` format.

**Mandatory translation policy (Claude must follow):**
- **Every** user-visible string in QML must be wrapped in `qsTr(...)`. Never hardcode display text.
- Whenever strings are added/changed, immediately update **all** languages: English (source), German (`-de.ts`), French (`-fr.ts`), Finnish (`-fi.ts`). Do not leave `type="unfinished"` entries.
- Workflow: sync the `.ts` files with the **`-recursive` form**, then fill in the `<translation>` for de/fr/fi (en is the source text):
  ```bash
  lupdate-qt5 -recursive qml -ts translations/harbour-sailorAI.ts \
      translations/harbour-sailorAI-de.ts \
      translations/harbour-sailorAI-fr.ts \
      translations/harbour-sailorAI-fi.ts
  ```
  Never run `lupdate-qt5 harbour-sailorAI.pro` — the `.pro` lists only a few QML files in `DISTFILES`, so that form wipes every translation of a file it does not see.
- A QML translation context is the **file's base name**: moving a string to another file orphans its translations. Harvest the old de/fr/fi values (`git show HEAD:translations/harbour-sailorAI-de.ts`) before running lupdate. lupdate's same-text heuristic may carry a value over but leave it flagged `type="unfinished"` — drop the attribute rather than re-translating.
- Gate: `grep -c 'type="unfinished"' translations/harbour-sailorAI-{de,fr,fi}.ts` must print `0` three times.
- Also localize user-facing keys in `harbour-sailorAI.desktop` (`Name[..]`, `Comment[..]`, share `Description[..]`) for de/fr/fi.

## Streaming Implementation

### How Streaming Works
1. **Detection**: `ChatPage.qml` checks if provider supports streaming via `providerTypes[alias.type].supportsStreaming`
2. **Request Setup**: `LLMApi.js` adds `"stream": true` to request data for supported providers
3. **Response Processing**: `XMLHttpRequest.LOADING` state triggers `processStreamChunk()` function
4. **Chunk Parsing**: Server-Sent Events format (`data: {...}`) parsed for content deltas
5. **UI Updates**: Real-time text updates via `chatModel.setProperty()` calls
6. **Completion**: `finalizeStreamingMessage()` saves complete content to database

### Streaming in the tool loop (🤖 ⚙️ mock server only)
Almost every request goes through `_generateWithTools` (web, assistant or folder tools). With a `streamCallback`, rounds of the OpenAI-compatible (types `openai`, `local`) and Ollama dialects are sent with `stream: true`; **Anthropic and Gemini rounds are not streamed** and arrive in one piece.
- **Reader** (`_newToolLoopStream`, `_pumpToolLoopStream`, `_parseToolLoopStreamChunk`, `_accumulateToolCallDelta`, `_toolLoopStreamResult`): reads complete lines only, collects `delta.tool_calls` by index until the round ends; then calls are run, or the text was the answer. The plain path of type `local` uses the same reader.
- **Fallbacks:** no event but one JSON body → parsed as before; an error naming "stream" before any text → same round again without streaming, remembered per alias+model for the app run; no `[DONE]` → the text counts, but a stream that breaks off inside tool-call arguments is an error and nothing is run; `{"error"}` inside a 200 stream is an error (also for the compaction resend).
- **`streamCallback(text, kind, count)`**: `text`, `log` (tool lines, sources), `retract` (drop the last `count` characters). **`options.progressCallback(kind, info)`**: `request`, `reading`, `thinking`, `toolcall`, `tool`. ChatPage takes both in `generationEvent` (status line, watchdog).
- **Status line:** `components/GenerationStatus.qml` in the input column, rules in `js/GenerationStatus.js` (waiting / reading / answering with words and ~tokens/s, time since the question; ticks only while seen).
- **QML's `XMLHttpRequest` has no `timeout`** (Qt 6.12: no such property), and `abort()` leaves the connection open (Qt 5.15, 6.12): a stopped answer goes on at the server. For `local`, `cancel()` therefore also sends `POST /api/cancel`.
- Test: `tests/qml/tool_stream_test.qml` + `mock_stream_server.py`.

### Thinking (🤖 ⚙️ mock server only)
- **Sources:** `delta.reasoning_content` / `reasoning` / `thinking` (types `openai`, `local`), `message.thinking` (Ollama), `thinking_delta` and `thinking` blocks (Anthropic; the app has no switch that asks for them), the same fields in a whole JSON body, and `<think>…</think>` / `<thinking>` inside the text (`_thinkSplit`, not for Anthropic and Gemini; a tag after a backtick or in a code block is text; no end tag = the rest is thinking). Gemini `thought` parts are not read.
- **Callback:** `options.thinkingCallback(text, kind, count)`, kind `retract` = drop the last `count` characters (`bmoe.reset`); never part of `streamCallback`. The completion callback gets the whole thinking as second argument, rounds of the tool loop separated by an empty line.
- **Never sent back:** history, compaction, tool rounds, previous-day summary and `chat_*` tools use `message` only. An answer that is only thinking has `message` "" and goes into the history as "(no answer)", because `filterRoleAlternation` would drop the next question.
- **Chat:** `ChatPage.streamingThinking` / `thinkingLive`: open block (last 8 lines) while the model thinks, one line once answer text arrives; it opens again when a later tool round thinks. Saved in `finalizeStreamingMessage`, also after Stop.
- **Plain streams** (`_newPlainStream`, `_pumpPlainStream`): complete lines only, else a lost `</think>` would hide the answer.
- Test: `tests/qml/thinking_test.qml`.

### Provider-Specific Streaming Formats
- **OpenAI/Ollama**: `data: {"choices": [{"delta": {"content": "text"}}]}`
- **Anthropic**: `data: {"type": "content_block_delta", "delta": {"text": "text"}}`
- **Gemini**: No streaming - instant full response

### Error Handling
- **Partial content preservation**: Streamed text saved even on connection failures
- **Role alternation**: Duplicate consecutive roles filtered out to prevent API errors
- **Clean state management**: All streaming variables reset on completion or error

## Markdown Rendering Policy

- Bot/user messages are rendered with `MarkdownRenderer.js` (RichText subset).
- Error messages stay plain text.
- Markdown-Rendering can be toggled per chat session; the global default is `/SailorAI/markdown_rendering_enabled`.

### Collapsible Content
Wide or verbose content is collapsed in chat bubbles and shown in dedicated dialogs:
- **Tables**: rendered as `📊 Tabelle anzeigen` → `TableViewDialog.qml`
- **Web-Tool log** (`🔍 Searching:`, `📄 Reading:` lines): rendered as `🔍 Web-Tools used (N calls)` → `ToolLogDialog.qml`
- **Sources block**: rendered as `📚 Sources (N)` → `SourcesDialog.qml`

### Sources Format
The web-tool loop emits a **Sources** block so that `MarkdownRenderer.js` can detect and collapse it.
- The block header must be the literal English word `Sources:` (the system prompt instructs the model to use this exact header even when the answer is in another language).
- Each source must be on its own line, prefixed by a number and a dot, e.g.:
  ```
  Sources:
  1. Page Title — https://example.com
  2. Another Title — https://example.org
  ```
- The em-dash (` — `) separator between title and URL is the canonical format.
- Emit this block only once per answer. If the model ever emits the block in multiple languages, `MarkdownRenderer.js` collapses all of them into a single placeholder.

## Debug System

### Debug Levels (DebugLogger.js)
- **0 - None**: Production mode, no logging
- **1 - Normal**: Errors and important events only
- **2 - Informative**: API calls, HTTP responses, provider switches
- **3 - Verbose**: Complete HTTP requests, streaming chunks, all operations

### Key Debug Output
- **HTTP Requests**: Full URL, headers, request body, curl equivalent
- **Streaming**: Individual chunk processing and content assembly
- **Provider Management**: Alias creation, model fetching, availability checks
- **Database**: Message saving and loading operations

## Database Schema

Bootstrapped in one transaction in `components/SimpleDatabase.qml` on every start: `CREATE TABLE IF NOT EXISTS` for tables, and **individually try/catch-wrapped** `ALTER TABLE ADD COLUMN` for new columns (one shared catch would roll the whole bootstrap back). No version bump, no foreign keys. Two indices: `idx_messages_conversation`, `idx_conversations_task`. An exception inside `transaction()` does **not** undo earlier statements (Qt commits them): writes of several statements go through `SimpleDatabase._atomic()` (savepoint).

**Invariant: a chat = its `chat_messages` rows with `active = 1`, ordered by `position`.** Never select the messages of a chat by `messages.conversation_id`. Branch, regenerate, variants, conversion, partial answers: [docs/CHAT_MODEL.md](docs/CHAT_MODEL.md).

### chat_messages
- `conversation_id`, `position`, `message_id`, `active` (default 1), PK of the first three. A message can be in several chats (branches share rows); several rows at one position = variants of an answer, exactly one active. Filled for old databases by `convertLooseMessages` at every start

### conversations
- `id` INTEGER PK AUTOINCREMENT, `name` TEXT
- `kind` TEXT — `NULL`/absent = normal chat, `'task'` = a task run (added via ALTER)
- `task_id` INTEGER — the owning task for a run (added via ALTER)
- `day` TEXT — ISO day of an assistant conversation (`kind='assistant'`)
- `summary` TEXT, `summary_upto` INTEGER — compaction summary of the older messages and the id of the last message it covers; `carry_over` TEXT, `carry_day` TEXT — summary of the previous assistant day (all added via ALTER)
- `folder_access` TEXT — Folder access of a normal chat: `{"all":true}` or `{"ids":[...]}` (folder `id`, else `name:<name>`), NULL = off (added via ALTER)
- `fork_of_conversation`, `fork_at_message` INTEGER — the chat and message this one was branched off (NULL = no branch; added via ALTER)

### messages
- `id` INTEGER PK, `conversation_id` INTEGER (the chat it was written in, for an older app version; not what a chat consists of), `role` TEXT (`'user'`/`'bot'`/`'error'`), `message` TEXT, `timestamp` INTEGER (JS `Date.now()` millis), `provider_alias` TEXT, `model_name` TEXT, `image_paths` TEXT (JSON array or NULL), `display` TEXT (short text shown instead of the message)
- `thinking` TEXT — what the model thought before a bot message, NULL = nothing; at most 60 000 characters (`ThinkingText.cap`, cut with "[…]"); only for the chat and the export, never sent to a model (added via ALTER)
- `partial` INTEGER — 1 = the answer is being written, 2 = the app ended meanwhile, 0 = complete (added via ALTER)

### proposals
- `id`, `kind` (`'event'`, `event_update`, `event_delete`, `note`, `note_update`, `note_remove`, `note_merge`, `mail_draft`), `payload` (JSON: title, start, end, allDay, location, notes, calendarUid, calendarName), `status` (`pending`|`accepted`|`dismissed`|`failed`; accept = conditional UPDATE from pending/failed, the claim against double taps), `conversation_id`, `message_id` (0 until the bot message is saved), `created_at`, `decided_at`, `result` (calendar name / failure reason). Indices `idx_proposals_conversation`, `idx_proposals_status`; signal `proposalDataChanged`; deleted with their conversation, unless a branch still has the message (then they move there)

### todos
- `id`, `title`, `notes`, `due` (`YYYY-MM-DD` or NULL), `status` (`open`|`proposed`|`done`), `origin` (`user`|`assistant`), `done_by` (NULL|`user`|`assistant`), `done_proposed` (0/1: the assistant suggests done; only the user's accept sets `done`), `created_at`, `updated_at`, `done_at` (ms), `source`, `conversation_id` / `done_conversation_id` (the chat whose `todo_add` / `todo_done` made the suggestion, NULL = unknown; the origin on the action dashboard). Index `idx_todos_status`
- `due_time` (`HH:MM` 24 h or NULL, only with `due`), `reminded_at` (ms the reminder for the current date+time was sent; NULL again when date/time change or the item is reopened) — via ALTER. Reminder rule in **js/TodoReminders.js** (`dueReminders`, `nextReminderAt`), sent by `app.checkTodoReminders` (timer while running + background check run); see `docs/ASSISTANT.md` "To-dos"

### tasks
- `id` INTEGER PK, `name` TEXT, `prompt` TEXT, `provider_alias` TEXT, `model_name` TEXT
- `web_search` / `auto_web_fetch` INTEGER — tri-state: `-1` inherit global, `0` off, `1` on
- `created_at`, `last_run_at`, `run_count` INTEGER (denormalised)
- `assistant`, `schedule` (HH:MM), `last_auto_day` (day of the last scheduled run, written before the start), `dest` (`day`|`own`), `background` INTEGER ("Start in the background"; NULL = on for a scheduled assistant task) — added via ALTER

## Tasks (reusable, manually-run prompt templates)

A normal task runs when the user taps Run. Assistant tasks may have a daily time: the scheduler in `harbour-sailorAI.qml` (`runDueAssistantTasks`, rules in `js/TaskScheduling.js`) starts them while the app process lives — in front when the Assistant tab or today's assistant chat is in front (decision Q4), otherwise, with "Start in the background" on, unattended on a registry page that is never pushed (decision "A", Dec 22, 2026; one at a time, a background wake waits for it up to 5 min; at most two failed background runs per day). A closed app runs nothing (Harbour cannot wake a closed app; `Nemo.KeepAlive` only wakes a live process). Details: [docs/ASSISTANT.md](docs/ASSISTANT.md) "Tasks in the assistant". Each run is an ordinary conversation stamped `kind='task'`+`task_id`, so streaming/markdown/web-tools/export are reused and follow-up questions work. Runs of normal tasks appear in the Chats list by default with a "Task: <name>" label (pulley filter "Show only task runs"); runs of assistant tasks with their own conversation (`dest='own'`) stay out of it and are reached through the Tasks page → run history. Tasks are managed on `TasksPage` (no tab). The run contract lives in `js/TaskRunner.js`:
- **Put everything in the `app.openChat({...})` props object**, never assign after — object properties apply before `Component.onCompleted`, so `loadAliases()` keeps the task's model. Assigning after would send on the wrong model.
- **`conversationId: 0`** (lazy create): all prefill/auto-send gates require `<= 0`; `saveMessage()` stamps `kind`/`task_id` at first send via `createTaskConversation()`.
- **`autoSendText: true`** fires the prompt with no keystroke (the `initialImages.length > 0` gate at ChatPage was widened to also accept text-only).
- Deleting a task **orphans** its runs (`kind`/`task_id` set NULL) — they stay as normal chats without the task label (runs of an assistant task then appear in the Chats list); nothing is destroyed.

## Keep generating (leaving a chat does not stop its answer)

Decision of Dec 21, 2026 (option 2). Silica destroys a page pushed by URL on pop, which killed the running request; so every ChatPage is created by `components/ChatPageRegistry.qml` (`app.openChat`) as an object with the registry as parent and pushed as an object. Silica then reparents a popped page back to the registry instead of destroying it (`PageStack.qml`, `container.cleanup`, owner check). Rules:
- **One live page per conversation.** The registry finds pages by `currentConversationId` (a new chat is found once its lazy id exists). `openChat` with the id of a live page pushes that page again (or pops back to it when it is still on the stack); a task prompt for it goes through `ChatPage.queueIncomingPrompt` (refused with a notice while an answer runs). An idle live page that already left the stack is destroyed and replaced by a fresh one.
- **Destroy = off the stack and not generating.** `sweep()` runs deferred (400 ms timer) after `pageStack` depth/busy changes and after every `isGenerating` change or page deactivation (`app.chatPageStateChanged`), never while `pageStack.busy`. An answer that ends off the stack is saved by its own finish path (`finalizeStreamingMessage`/`saveMessage`), then the page goes.
- **Cancel:** Stop button in the chat; chat list row: busy indicator + context menu "Cancel answer" (`app.cancelChat`); cover action Stop (`app.stopAllGenerations`). Deleting a conversation (Chats, Assistant days, task runs) cancels its answer first. A stop sets `endedByStop`, so no "answer ready".
- **Finished off-screen:** `app.notifyAnswerFinished`: with the app in front a notice "Answer ready: <name>"; in the background a notification whose tap opens the Chats or Assistant tab. ChatPage reports the end deferred (`answerEndTimer`, 0 ms) and only if `isGenerating` is still false: the send path after the summaries sets it false and at once true again.
- **Background pages:** `openChat(props, { background: true })` makes a page that is never pushed (scheduled background run); refused (null) when the conversation already has a live page; destroyed by the sweep when idle like any page off the stack.
- **No dialogs from the agent loop:** `memory_propose` stores a note proposal card (since Dec 22, 2026) instead of opening a dialog, so a page off the stack or a background run never waits for the user.
- **Closing the app** ends a running answer; the text so far is stored by `components/PartialSaver.qml` (at most every 3 s) and shown as interrupted ([docs/CHAT_MODEL.md](docs/CHAT_MODEL.md)). `pageStack.previousPage.loadConversations()` in ChatPage is a no-op (Silica's `previousPage` is a function), so the chat list refreshes only when the tab host becomes active.

## Orientation (landscape on the phone)

Status: 🤖 AI-generated, ⚙️ static check only; nothing was looked at on a device (checklist in `TODO.md`).

- **Rule:** every `Page` and `Dialog` (also inline ones such as `Component { Page { … } }`, `DatePickerDialog`, `TimePickerDialog`) sets `allowedOrientations: Orientation.All`. A Silica page is portrait-only by default; the window's `allowedOrientations: defaultAllowedOrientations` only restricts. A page without the line turns the screen back to portrait when pushed from a landscape page. `tests/orientation_check.py` (in `scripts/run-tests.sh`) fails on a missing or restricting line.
- **Two exceptions, on purpose:** `CameraCapturePage` and `NextcloudQrScanPage` stay `Orientation.Portrait` (camera preview).
- **Width rule:** `app.contentMaxWidth` (harbour-sailorAI.qml: about 90 characters at `fontSizeSmall`, never less than the portrait screen width, so portrait is unchanged). Forms and dialogs keep their header full width and put everything below it into an inner `Column { width: Math.min(parent.width, app.contentMaxWidth); anchors.horizontalCenter: parent.horizontalCenter }`. In the chat, bubbles, proposal cards and the input row live in a centred lane (`ChatPage.laneWidth`). List rows stay full width (Silica convention); only card/button content inside a row is capped (ReviewPage, TodoTab).
- **Layout by `isLandscape`/`isPortrait` of the page**, not `width > height` or `Screen.width` (they do not follow the rotation animation). Tabs (root `Item`) ask `hostPage`.
- **Little height in landscape:** the chat puts attach/task and send beside the text field (portrait: below it, as before) and hides its `PageHeader` while the keyboard is open (`compactChrome`); the tab strip gets `compact` (icon beside label, `Theme.itemSizeSmall` high).
- Not done: the tablet two-column view (list left, chat right); see `TODO.md`.

## Hints (first-use tips on the real pages)

Status: 🤖 AI-generated, ⚙️ key list and reset tested headless; no hint was seen on a device (checklist in `TODO.md`).

- **Blocks:** public Silica only: `FirstTimeUseCounter`, `InteractionHintLabel`, `TouchInteractionHint`, `TapInteractionHint`, `PulleyAnimationHint` (BSD; read on the phone under `/usr/lib64/qt5/qml/Sailfish/Silica`). The private module `Sailfish.Tutorial` is not used.
- **components/AppHint.qml** wraps counter + label + optional `gesture` component. A hint shows when its counter allows it, the page's `when` holds and `Qt.application.active`; after 0.6 s, for 6 s, once per page instance; it is counted when it shows and hidden when `when` ends. No MouseArea: a hint never takes input. Pages anchor it to the area the label may cover.
- **js/Hints.js** is the one list: `NAMES`, key = `/SailorAI/hints/<name>` (a plain dconf key, as `FirstTimeUseCounter` is a `ConfigurationValue`), `LIMIT` 2, `START` 1 (shown while 1 ≤ count ≤ 2, so twice; Silica's own `reset()` writes 0 and would give three).
- **The five:** `chats_pulley` (ChatsTab: the menu peeks out + line; waits for `tab_swipe`), `tab_swipe` (ConversationListPage: swipe gesture + line), `assistant_sources` (AssistantTab in front: line + tap mark on the Sources row), `proposal_card` (ChatPage with an undecided card, `hasOpenProposalCard`: line at the top, area ends above the input, not with `compactChrome`), `chat_folder_access` (ChatOptionsPage in a normal chat: a `Label` under the switch, part of the form).
- **Reset:** Settings → About → "Show hints again" (`AboutPage.resetHints` → `Hints.resetAll`) writes `START` into every key; open pages follow (`AppHint` listens to its counter). The system switch `/desktop/sailfish/silica/hints_enabled` turns all hints off (Silica).
- **A new hint:** add the name to `Hints.NAMES`, one `AppHint { hintName: "…" }` on the page, and the file to the list in `tests/qml/hints_test.qml` (it fails on a name that is not listed or used twice).
- **pages/GettingStartedPage.qml** (About → "Getting started"): five links to existing settings pages, no state.

## Adding New Providers

### 1. Define Provider Type (LLMApi.js, `_apiConfig.api_endpoints`)
```javascript
"newprovider": {
    "name": "New Provider Name",
    "type": "newprovider",
    "description": "…", "signupUrl": "…",
    "base_url": "https://api.newprovider.com/v1",
    "endpoints": { "chat": "/chat", "models": "/models", "streaming": "/chat" },
    "authentication": { "header": "Authorization", "prefix": "Bearer " },
    "features": { "supportsStreaming": true, "supportsImages": false, "supportsThinking": false },
    "defaultModels": [],
    "headers": { "required": ["Content-Type"], "optional": {} }
}
```

### 2. Add URL Construction Logic (EndpointBuilder.js / ApiAbstraction.js)
Handle provider-specific URL patterns and authentication headers.

### 3. Add Streaming Format (ApiAbstraction.js, `processStreamChunk`)
If provider supports streaming, add response parsing logic in `processStreamChunk()`.

### 4. Update Settings UI (SettingsPage.qml)
Add provider to the available types in the provider creation dialog.

## Common Issues and Solutions

### Task Runs Leaking into / Hiding the Chat List
- Filtering conversations by kind **must** use `COALESCE(c.kind,'chat')`, never a bare `c.kind <> '…'` — `kind` is `NULL` for every conversation created before the column existed, and `NULL <> 'task'` is `NULL` (not true), which would hide the entire pre-existing chat history.
- `loadConversations()` (no parameter since the Tasks tab was removed) falls back to `loadConversationsSimple()` in its catch. **Both** build their WHERE clause from the one helper `_chatListWhere()` (no assistant days, no runs of assistant tasks), so the fallback cannot filter differently. The "only task runs" filter is applied in `ChatsTab` on the returned rows, so the cover count (`totalCount`) always covers every chat. `chatsForTool(limit, includeTasks)` (assistant chat tools) is separate and still excludes task runs by default.

### A Task Run Uses the Wrong Model on First Run After a Fresh Install
- If the model cache is cold, `loadModels()` may fire an async `fetchModelsForAlias()` whose callback changes `selectedModel` **after** the run already auto-sent. `autoFetchModelsForAllProviders()` warms the cache at startup, so this only bites the very first run on a fresh install with a slow provider. A Timer does not help (it does not wait for the network); accepted as-is.

### Sandboxed App Reads 0 Events / 0 Accounts / 0 Mails
- The data permissions (`Calendar`, `Accounts`, `Email`) mount the data but it stays unreadable unless the desktop file also lists **`Privileged`**; mail needs `Accounts` as well. Closed-app restart required after changing `Permissions`. Evidence and checks: [docs/SFOS_SANDBOX_NOTES.md](docs/SFOS_SANDBOX_NOTES.md).

### Nextcloud WebDAV from QML
- `PROPFIND` needs an XML body (400 without); `POST` + method override gives 501. More QML limits: [docs/SFOS_SANDBOX_NOTES.md](docs/SFOS_SANDBOX_NOTES.md).

### App Not Launching from Homescreen (D-Bus Activation)
- With `X-Maemo-Service` set, lipstick launches the app via D-Bus method call — D-Bus **object paths and interface names must not contain hyphens** (only `[A-Za-z0-9_]`), so use `/harbour/harbour_sailorAI` and `harbour.harbour_sailorAI`.
- The **service (bus) name** `harbour.harbour-sailorAI` keeps its hyphen: bus names allow it, and Sailjail only permits owning `OrganizationName.ApplicationName`. Keep `.desktop` `ExecDBus` identical to the D-Bus `.service` `Exec` line (absolute path).

### Favorites or Vision Tags Revert After Leaving a Page
- Every favorite/vision mutation **must** be followed by `providerAliasesConfig.value = LLMApi.saveProviderAliases()`. `AliasManager` mutates only its in-memory `providerAliases`; `ChatPage.onStatusChanged` (→ `PageStatus.Active`) reloads from `/SailorAI/provider_aliases`, so an unsaved change is silently overwritten from stale JSON.
- Use `setAliasFavoriteModels(id, array)` to add a favorite, **not** `addFavoriteModel()` — the latter does not resync the scalar `alias.favoriteModel` that `getAliasFavoriteModel()` reads.
- Favorites are never pruned: a favorite naming a model the server dropped is hidden by `sortModelsByFavorites`, not deleted.

### Model Selection Not Persisting
- Check `saveCurrentSelection()` calls in the `ModelPickerPage.modelSelected` handler
- Verify `ConfigurationValue` keys are correct
- Ensure `restoreLastSelection()` runs on app startup

### Streaming Not Working
- Verify `typeInfo.supportsStreaming` is `true` for provider
- Check for proper `streamCallback` parameter in `generateContent()` calls
- Enable verbose logging to see streaming enablement messages

### 404/403 API Errors
- Use verbose logging to see complete HTTP requests
- Verify API key format and headers for provider
- Check URL construction for provider-specific patterns

### Empty Chat Messages
- Ensure `finalizeStreamingMessage()` is called in both success and error cases
- Check database saving with `saveMessage()` calls
- Verify message roles are alternating properly
