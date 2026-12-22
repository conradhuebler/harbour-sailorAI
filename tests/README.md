# Tests

Status: 🤖 AI-generated, ⚙️ machine-tested on the desktop (Manjaro, Qt 6.12 `qml6`, `qmllint-qt5`). No check here runs on the phone.

Automated checks that run on the desktop, without the phone and without the Sailfish SDK. Each one guards against a bug that was found only on the device.

```bash
scripts/run-tests.sh              # all checks, one summary line each, exit 1 if any fails
scripts/run-tests.sh -v           # also print the output of passing checks
scripts/run-tests.sh --selftest   # broken input on purpose: every case must be caught
RUN_TESTS=1 scripts/build-rpm.sh  # checks first, no RPM if one fails
```

Needs `python3` with Pillow, `qml6`, `qmllint-qt5`, `lupdate6` and `cmp`. A missing tool turns its check into SKIP, not PASS.

## What each check protects against

| Check | Files | Protects against |
|---|---|---|
| QML duplicate members | `dupscan.py` | the same `function`, handler (`onIsGeneratingChanged`), property, signal or `id` twice in one object: the page does not load (white screen, "page loading failed"). qmllint-qt5 does not see it. The scanner parses the object tree, so the same name in sibling objects, JS object keys or function bodies is not reported (`fixtures/dup_clean.qml` must give 0). Vendored `qml/modules/` is skipped. |
| qmllint-qt5 syntax | | syntax errors in every app `.qml` and `.js` file |
| translations | `translations_check.py` | a `.ts` file that is no longer valid XML; `type="unfinished"` in de/fr/fi; `qsTr()` strings missing from the `.ts` files (lupdate6 on temp copies must report 0 new; the real files are never touched) |
| shared JS copies | | `qml/js/` and `api-abstraction-layer/src/js/` drifting apart (ApiAbstraction, AliasManager, EndpointBuilder, ConfigLoader). DebugLogger.js differs on purpose for now: WARN only (TODO.md) |
| static checks | | a page that decides a to-do suggestion or a proposal card by calling the database or `Proposals.js` itself instead of the app's one function per decision (the chat card, the To-dos tab and the action dashboard would drift apart); a chat pushed by `ChatPage.qml` URL instead of `app.openChat` (its answer would die on pop); `BackgroundActivity` (the device has only `BackgroundJob`); `Privileged` missing in the `.desktop` permissions (calendar, mail and accounts read 0 items) |
| page orientation | `orientation_check.py` | a `Page`/`Dialog` (root or inline, also `DatePickerDialog`/`TimePickerDialog`) without `allowedOrientations: Orientation.All`, or one restricted to portrait: a Silica page is portrait-only by default, so such a page turns the screen back to portrait when pushed from a landscape page. `CameraCapturePage` and `NextcloudQrScanPage` must stay `Orientation.Portrait` (camera preview). Only the setting is checked, not how a page looks in landscape. System picker pages pushed by name are not checked. Vendored `qml/modules/` and the cover are skipped. |
| QML compile | `qml/load_components.qml` | the app QML files without Sailfish/Nemo imports (5 components) must compile in qml6 |
| JS/logic tests | `qml/*_test.qml`, `todo_sql_check.py`, `notifications/`, `calendar/` | compaction and context window, to-do tools and SQL, `calendar_create` only into the chosen calendar (mock `cal`; real `CalendarNotebooks`/`CalendarAccess` against a stub `org.nemomobile.calendar`), proposal cards (`proposals_test.qml`: the `proposals` table on the real `SimpleDatabase.qml`, `calendar_create` in ask mode writes nothing, accepting writes once even on a double tap and refuses a read-only/unset calendar; the card UI itself is Silica and not covered), changing and deleting events (`calendar_modify_test.qml`: `calendar_update`/`calendar_delete` only for single events of the chosen calendar, direct vs ask vs unattended, result texts, cards `event_update`/`event_delete` accepted once, stale cards refused; `calendar/calendar_access_test.qml`: `CalendarAccess.update`/`remove` against the stub module), note proposals (`memory_proposals_test.qml`: `memory_propose` stores a `note` proposal and writes no note, refusals at proposal time (empty, too long, already a note, already proposed, 200 notes, the 60 000-character storage cap), the tool text; Save re-checks the limits and duplicates at the tap, writes once also on a tap during the write, store failure, Edit, Dismiss, review rows and "Done today"; real `SimpleDatabase.qml`; the card and the dialog are Silica and not covered), the note selection (`memory_select_test.qml`: `js/MemorySelect.js` alone: pinned cap, word scoring with stop words and prefix match, recency ties, fallback, budget, left-out counts, the model-pick request and the defensive parsing of its answer; through `LLMApi`: the reader/writer for old strings and objects, add/update/pin/remove, limits and texts, the prompt line "N of M notes shown", `memory_search` over mixed stored data, its tool line; the notes page, the settings and the extra request with its timer and Stop are not covered), the action dashboard (`review_test.qml`: `js/ReviewLogic.js` order, section counts, bulk ids, origin, "Done today"; on the real `SimpleDatabase.qml` the origin columns of `todos` also on an old table, `conversationInfo`, the "decided today" queries, a second decision changes nothing; the page `ReviewPage.qml`, the origin tap and the scroll to the message are Silica and not covered), the scheduler rule (`task_scheduling_test.qml`: `js/TaskScheduling.js` decide table: in front the old rule, "Start in the background" on/off, ran today, two failures, busy run or day conversation, no provider/model; `tasks.background` on the real `SimpleDatabase.qml`, NULL = on; the timers, the wake and the page stack are not covered), mail-watch rules, folder access in chats and the `folder_write` guard (mock WebDAV), the chat page registry (fake page stack, also background pages that are never pushed), the interaction hints (`hints_test.qml`: every `hintName` in the pages is in `js/Hints.js` and used once, keys unique under `/SailorAI/hints/`, the reset writes the start value into every key, no `Sailfish.Tutorial` import; whether and how a hint shows is Silica and not covered), notifications + mail watcher (stub Nemo modules), context-window detection (mock provider). Mock servers are started on free ports and stopped afterwards |
| photo resize | `resize_test.py` | the resize gave a black JPEG (Canvas.drawImage of an Image item) and before that hung (Canvas.loadImage of the full photo). The test cuts `resizeImageFile` out of `qml/pages/ChatPage.qml` at run time, runs it on a generated 4000×3000 JPEG with four colour regions and checks the result: long edge ≤ 1280, luminance standard deviation > 20, at least 3 dominant colours. If the function is gone or no longer uses `sourceSize`/`grabToImage`/`saveToFile`, the test fails. Negative control: the rejected Canvas path must be flagged black (it is, in qml6 offscreen) |

Each QML test prints `RESULT: <n> failures` as its last line; the runner passes it only with exit 0, `RESULT: 0 failures` and no `ReferenceError`/`TypeError`/`SyntaxError` in the output.

## Self-test

`--selftest` shows that the checks fail when they should: a duplicate `onIsGeneratingChanged` planted in a temp copy of `qml/`, a page copy without its `allowedOrientations` line and one set to `Orientation.Portrait`, the fixture `fixtures/dup_planted.qml` (duplicate function, handler and id: all 3 must be found, and qml6 itself must refuse the file), and a black JPEG fed to the image check. The tree is not modified.

## Not covered (needs Silica or the device)

- Every page, dialog and the cover (51 of 56 QML files import Sailfish or Nemo, which qml6 on the desktop does not have): layout (also in landscape: see the checklist in `TODO.md`), page navigation, pulley menus, the keyboard, bindings to Silica types.
- The real device modules: camera, share, file pickers, calendar, mail, accounts, notifications, `Nemo.KeepAlive`, D-Bus activation, the sandbox (permissions).
- Qt 5 and the phone's GPU: the photo test runs ChatPage's code in Qt 6 offscreen; that Qt 5 on the device renders `grabToImage` the same way is not shown.
- Real providers (network, streaming, tool calls of a real model); the tests use mocks.
- Translations: only presence is checked, not wording or that strings fit on the screen.
