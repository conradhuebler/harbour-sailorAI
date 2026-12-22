# UX review: tabs, chat, settings, assistant

Status: 🤖 AI-generated review (Dec 21, 2026), based on commit `cae251e` plus the uncommitted working tree of that day.
Nothing in here is implemented. Marks: **[code]** = read in this repository, **[device]** = read in the Silica / Jolla
sources on the test phone (Sailfish OS 5.2.0.22, "Jolla Phone" `jp2601`, 1032 px wide, pixel ratio 1.5),
**[assessment]** = my judgement, not checked on a running UI.

## 1. Method and limits

- Read: `CLAUDE.md`, `docs/ASSISTANT.md`, `TODO.md`, all files in `qml/pages` and `qml/dialogs` named in section 2,
  `components/TabHeader.qml`, the tool-label code in `js/ApiAbstraction.js`, the German `.ts` file for the terms.
- Read on the phone (read-only): `/usr/lib64/qt5/qml/Sailfish/Silica/` (`qmldir`, `plugins.qmltypes`, `Page.qml`,
  `ApplicationWindow.qml`, `IconButton.qml`, `SlideshowView.qml`, `PullDownMenu.qml`, `private/TabView.qml`,
  `TabItem.qml`, `TabBar.qml`, `TabButton.qml`, `PulleyMenuBase.qml`, `ComboBoxController.qml`), the tabbed stock apps
  (`/usr/share/jolla-clock/pages/`, `/usr/share/sailfish-audiorecorder/qml/pages/`, `/usr/share/jolla-settings/pages/MainPage.qml`)
  and the icon list in `/usr/share/themes/sailfish-default/silica/z1.5/icons-monochrome/`.
- Not possible: running the app, screenshots, touching anything. Every statement about how something *looks or feels*
  is an assessment. No Sailfish design guideline is quoted from memory; platform claims point to a file.

## 2. Screen inventory

| Screen | Purpose | Reached by | Main weakness |
|---|---|---|---|
| `ConversationListPage` (tab host) | `TabHeader` + `SlideshowView` with 3 tabs | app start | pulley starts below the tab strip; tab label and `PageHeader` say the same thing twice |
| `ChatsTab` | chat list, New Chat / Describe / Translate | tab 1 | with no provider all three buttons are disabled without a reason; long-press on New Chat is hidden |
| `TasksTab` | task templates, play button per row | tab 2 | tap opens run history, the same tap in the Assistant tab runs the task |
| `AssistantTab` | today, briefing set-up, assistant tasks, earlier days | tab 3 | does not show which sources are on; days cannot be deleted; no link to its settings |
| `ChatPage` | chat, input, toggles | list rows, tasks | up to 8 unlabeled icon buttons; no stop; pulley holds a dead entry |
| `TaskRunsPage` | runs of one task | tap a task | section headers show raw keys (`today`, `month:2026-11`) |
| `TaskEditPage` (Dialog) | create / edit a task | pulley, context menu, briefing set-up | time as free text; description contradicts "Result goes to" |
| `TaskRunDialog` | start a task inside an assistant chat | play button in the input row | always shows the prompt editor; offers all tasks, ignores their model |
| `SettingsPage` | everything | pulley of every tab and of the chat | one long page, 8 sections, two switches under the wrong header |
| `AssistantFoldersPage` → `FolderTypePage` → `FolderEditDialog` → picker | folders for the assistant | Settings → Assistant | four screens to add one folder; name asked before the folder is chosen |
| `AssistantMemoryPage` / `MemoryEditDialog` | notes | Settings → Assistant; proposal during a chat | a note beyond the limit is dropped silently |
| `ModelPickerPage` | model choice | header tap in chat, settings, task edit | no finding beyond `CLAUDE.md` (not reviewed in depth) |
| `ExportDialog`, `TableViewDialog`, `ToolLogDialog`, `SourcesDialog`, `InfoDialog`, `RenameDialog` | helpers | chat / list | portrait only, also when opened from a landscape chat |

## 3. Findings (ordered by value)

### F1. Pulley starts below the tabs — annoying
**Where:** `ConversationListPage.qml` 419-462 (`TabHeader` anchored to the top, `SlideshowView` anchored to
`tabHeader.bottom`), each tab's `SilicaListView { clip: true; PullDownMenu {…} }`.

**Why [code]:** a `PullDownMenu` lives in its flickable's content (`PulleyMenuBase.qml:242`, `parent = flickable.contentItem`)
and each list is clipped to the area below the strip, so the menu can only appear there.

**How Jolla solves it [device]:**
- Tab types exist only as **private** API: `private/qmldir:23-26` (`TabBar`, `TabButton`, `TabItem`, `TabView`);
  the public `qmldir` has none, and there is no Silica 1.1 module. `PagedView` is public (`plugins.qmltypes:1249-1252`).
- Stock apps use them with `import Sailfish.Silica.private 1.0`: `jolla-clock/pages/MainPage.qml:84-114`,
  `sailfish-audiorecorder/qml/pages/MainPage.qml:16-33`, `jolla-settings/pages/MainPage.qml:31-47`.
- Mechanism: the tab's flickable covers the **whole page, also under the strip** (`TabItem.qml:53-60`: height = view
  height when the flickable has a pulley; `:63` unclipped). The content starts with a spacer as high as the strip
  (`jolla-clock/pages/AlarmView.qml:47`, `Item { height: topMargin }`, fed from `tabs.tabBarHeight`). The strip is moved
  by the scroll offset: `TabItem.qml:47-49` (`_yOffset = contentY - originY`) and `TabView.qml:72`
  (`y: Math.max(0, -yOffset)`). Pulling down pushes the strip down together with the content, and the menu comes from
  the top edge of the screen.
- No stock tab page has a `PageHeader` inside a tab (grep in the three apps): the strip is the header.

**Candidates:**

| Candidate | Verdict |
|---|---|
| A. Silica `TabView`/`TabBar`/`TabItem` | Works as in stock apps, brings cutout margin (`TabBar.qml:75-79`), landscape height and a background. But private import; tabs load **asynchronously** and are deleted 30 s after leaving them unless `allowDeletion: false` (`TabView.qml:95`, `TabItem.qml:71-78`), which breaks the host's assumption that `chatsTab` exists before `Component.onCompleted` (cover count, `loadConversations()` shim). Larger change. |
| **B. Same mechanism with the vendored `TabHeader` and public API** | **Recommended.** About 25 lines in 5 files, no new type, loaders stay synchronous. |
| Strip inside each list's `header` | Three strips sliding with the pages; more code than B for the same result. |
| One page-level pulley | Rejected already in the code comment (415-418): reachable only over the strip. Still true. |
| Move Settings/About elsewhere | Useful (F7) but does not fix the position. |
| `PageHeader` with drop-down | No such Silica type on the device (`qmldir`). |
| Leave as is | Keeps the complaint. |

**Sketch of B** (not run; names are proposals):

```qml
// ConversationListPage.qml
readonly property Item currentTab: swipeView.currentIndex === 0 ? chatsTab
                                 : swipeView.currentIndex === 1 ? tasksTab : assistantTab
// < 0 while a pulley is pulled, > 0 when the list is scrolled (formula of TabItem.qml:47-49)
readonly property real tabYOffset: currentTab && currentTab.flickable
        ? currentTab.flickable.contentY - currentTab.flickable.originY : 0
readonly property real tabBarHeight: tabHeader.height

SlideshowView { id: swipeView; anchors.fill: parent /* was: top: tabHeader.bottom */ … }

TabHeader {                 // declared after swipeView, so it is drawn above it
    id: tabHeader
    width: parent.width     // no anchors.top
    y: -page.tabYOffset     // down with the pulley, up and away when the list is scrolled
    visible: y > -height
    …
}
```
```qml
// ChatsTab.qml, TasksTab.qml, AssistantTab.qml
property alias flickable: listView
SilicaListView {
    id: listView
    anchors.fill: parent
    // clip: true   <- remove, the list now covers the page
    header: Column {
        width: listView.width
        Item { width: 1; height: hostPage ? hostPage.tabBarHeight : 0 }   // replaces the PageHeader
        …
    }
}
```

**The three checks you asked for:**
- *Pull-down reachable over the whole tab:* yes by construction, the list covers the page and owns the menu. A drag that
  **starts on the strip** does not open it, because the strip's `BackgroundItem`s take the press and the list is not
  their parent. [assessment; the Jolla `TabBar` is a sibling of the content in the same way, `TabView.qml:66-82`]
- *Swipe between tabs:* `SlideshowView` and its delegates are untouched.
- *Cover / page lifecycle:* the `Loader`s stay synchronous, `chatsTab`/`tasksTab`/`assistantTab`, `count`, the
  `loadConversations()` shim and `onStatusChanged` are untouched.

**Known trade-offs of B:**
- `y: -tabYOffset` lets the strip scroll away with a long list (tap-switching needs a scroll to the top, swiping still
  works). Pinning it (`Math.max(0, -tabYOffset)`, as Jolla does) needs an opaque background behind the strip; Jolla
  uses the private `BackgroundRectangle` with `__silica_applicationwindow_instance._backgroundColor` (`TabView.qml:74-81`).
  See question Q1.
- On a tab change the strip jumps to the other list's offset. [assessment]
- The vendored strip has no margin for a display cutout; `PageHeader.qml:67` and `TabBar.qml:75-79` add
  `Screen.topCutout.height` in portrait. Whether `jp2601` reports a cutout is not verified. This exists today already.

### F2. First start without a provider is a dead end — blocks use (new users only)
**Where [code]:** `ChatsTab.qml` 92, 109, 127 (`enabled: app.hasActiveProviders`), placeholder 266-270.
The three buttons are greyed out, and the hint says "Pull down to access settings or tap 'New Chat' to start",
although New Chat cannot be tapped. Nothing says that a provider is missing.
**Proposal:** when `!app.hasActiveProviders`, show a `ViewPlaceholder` "No provider yet" with a `Button`
"Add provider" that opens Settings; hide the three buttons in that state. Needs 2 strings.

### F3. Chat input row: up to eight unlabeled icons, state shown by opacity only — annoying
**Where [code]:** `ChatPage.qml` 2176-2280.

| Icon | Meaning | Kind | Notes |
|---|---|---|---|
| `icon-m-play` | start a task | action, assistant chats only | same icon as "Run" in the Tasks tab, but opens a dialog instead |
| `icon-m-document` | attach a text file | action | |
| `icon-m-image` | attach an image | action, vision models only | |
| `icon-m-search` | web search on/off | toggle, **writes the global setting** | |
| `icon-m-link` | auto-fetch URLs on/off | toggle, **writes the global setting** | a link icon reads as "insert link" |
| `icon-m-edit` | Markdown rendering on/off | toggle, this chat only | a pencil reads as "edit" |
| `icon-m-time` | date/time in the system prompt | toggle, **writes the global setting** | |
| `icon-s-message` / `icon-s-sync` | send / busy | action | small icon for the primary action; disabled while generating |

- No label, no hint, no long-press help. Off is `opacity: 0.4`, which is also how Silica shows *disabled*. [assessment]
- Three toggles change app-wide defaults from inside one chat, one changes only this chat; they look the same.
- Width: `IconButton` is `Theme.itemSizeSmall` wide (`IconButton.qml:53`). Eight of them plus six gaps of
  `paddingSmall` come to about 1014 px of 1032 px on this phone **if** `itemSizeSmall` = 80 × pixel ratio (the value
  is not readable from QML sources). On a narrower device the row overflows; the spacer (2261-2264) then gets a
  negative width. [assessment]
- The row starts at x = 0, without `Theme.horizontalPageMargin`.

**Proposal:** three buttons in the row: **attach** (`icon-m-attach`, opens the existing chooser page 211-260 extended
by "Text file"), **task** (assistant chats only), **send** (`icon-m-send`; while generating `icon-m-stop`, see F4).
The four toggles move to a "Chat options" page with `TextSwitch`es, opened from the pulley; each switch says in its
description whether it applies to this chat or to all chats. All icon names exist on the device (icon directory above).
Needs about 6 strings, most can reuse the texts already in Settings ("Include current date and time" …) only if they
stay in the same file — a QML translation context is the file name, so they have to be copied.

### F4. A running answer cannot be stopped — annoying
**Where [code]:** no `abort`/cancel in `ChatPage.qml`; the send button is only disabled (2274-2275). With web tools and
up to 15 iterations the user waits or leaves the page.
**Proposal:** send button becomes a stop button while `isGenerating`. Needs an abort path in `ApiAbstraction.js`
(XHR `abort()` and a flag that ends the tool loop); the partial text is kept as today on connection errors.

### F5. Starting a task inside an assistant chat — annoying (the maintainer's complaint; another agent is on it)
**Where [code]:** `TaskRunDialog.qml`, `ChatPage.chooseTask()` 678-715.
- The dialog always shows the full prompt in a `TextArea`; the common case "run it as it is" costs: play → (combo) → Run.
- It lists **all** tasks, also those not marked for the assistant (`loadTasks()`, line 22).
- The task's own model and web settings are ignored; the run uses the chat's model (only the text is taken, 691-692).
- If an answer is still running, the task is not sent and only the log says so (704-706); the prompt stays in the input.
- With more than a few tasks the `ComboBox` opens a separate page (`ComboBoxController.qml:120`), one more step.

**Proposal:** replace the dialog by a list page: one row per task (assistant tasks first), **tap = run now**; context
menu "Change for this run…" opens today's editor with the "Save the change to the task" switch. Disable the play
button while generating. Show under each row the model only if it differs from the chat's and say that the chat's
model is used, or honour the task's model (Q3).

### F6. The Assistant tab does not show what the assistant may see — annoying
**Where [code]:** `AssistantTab.qml` 154-261. Sources are five separate settings three levels away
(pulley → Settings → scroll to the last section). An assistant with everything switched off looks the same as one
with mail access. There is no placeholder and no explanation on first use; the only guidance is the briefing row.
**Proposal:** see section 4 (a "Sources" row with one line of state, and an own settings page).

### F7. Pulleys: duplicated, partly dead, primary actions missing — annoying
**Where [code]:**
- Every tab repeats Settings and About (`ChatsTab` 60-73, `TasksTab` 59-72, `AssistantTab` 143-152).
- `ChatPage` 1637-1671: "Advanced LLM Parameters" opens a dialog whose result nobody reads (no `accepted` handler,
  fixed `temperature: 0.7, seed: -1`) — a control without effect. "Back to Conversations" duplicates the back
  gesture and is wrong in an assistant chat. "Provider: …" duplicates the header tap.
- The chat's pulley belongs to the outer `mainFlickable`, the message list is an inner `SilicaListView` (1695). A pull
  on the messages moves the inner list, so the menu is probably reachable only from the header, as the comment at
  1685-1686 implies. [assessment, not checked on the device] This is the same class of problem as F1.
- "New chat with another model" exists only as long-press on New Chat (`ChatsTab` 94).

**Proposal:** per tab only what belongs to it, Settings always the top entry:
Chats: Settings · Show/Hide task runs · New chat with model… — Tasks: Settings · New task —
Assistant: Settings · Assistant settings · New assistant task. About moves into the Settings page (pulley or last row).
Chat: Settings · Chat options · Export chat; remove the dead entry until parameters are really applied. Later: make
the message list the page's flickable (`PullDownMenu` inside `chatView`, `PageHeader` as its `header`).

### F8. Settings: one long page, wrong grouping — annoying
**Where [code]:** `SettingsPage.qml` 380-949. Order: Providers, Default model, Photo & Vision, Images, Advanced (debug),
Web tools, Assistant.
- "Answer in system language" and "Include current date and time" (820-835) stand under the "Web tools" header.
- "Advanced" (debug level, log file) sits in the middle, before features most users need.
- "Assistant" mixes two links styled as plain labels (842-866, no value, no arrow), four access switches, two
  compaction combos and one more switch. The links do not say how many folders or notes exist.
- "Add provider" exists only in the pulley; the empty hint (396) explains it, a button would not need explaining.

**Proposal:** Settings keeps Providers and "Model for new chats" and becomes a menu of sub-pages with a one-line state
each (`ValueButton`-like rows): **Chat** (language, date/time, Markdown default, photo actions, image size),
**Web tools**, **Assistant**, **Diagnostics** (debug level, log file), **About**. First step with the best ratio:
only the Assistant block moves to its own page (section 5, step 4).

### F9. Terms — polish, but they cost understanding
[code] for the strings, [assessment] for the judgement.
- **Chats / Tasks / Assistant** as tabs are fine. German mixes "Tasks" (tab) with "Aufgabe ausführen" (dialog): pick
  one, recommended "Aufgaben".
- **"Run in the assistant"**: says where, not what changes. Proposal: "Assistant task" with the existing description.
- **"Result goes to"** / "Today's assistant chat" / "Its own conversation": proposal "Show result in" / "Today's
  assistant chat" / "A separate chat". The switch description above it (`TaskEditPage` 94) still says the result is
  added to today's conversation, which is false for the second option.
- **"Assistant memory"** / "Assistant folders": inside an Assistant page plain "Notes" and "Folders" are enough;
  "memory" suggests the model remembers by itself, while the page says nothing is saved without confirmation.
- **"Inherit global"** (web search of a task): proposal "As in Settings".
- **"Conversation"** and **"Chat"** are both used for the same thing ("No conversations yet", "New Chat",
  "Export chat", "Its own conversation"). Use "chat" in the UI.
- **"Set up the morning briefing"** disappears as soon as *any* assistant task exists (`hasBriefing` is set for every
  assistant task, `AssistantTab` 50-59), not when a briefing exists.
- "via <model> (<provider>)" under each answer is hard-coded English (`ChatPage` 1884-1889).

### F10. Tool calls and failures are shown as raw or not at all — annoying
- **Tool line [code]:** `ApiAbstraction.js:2021-2025` builds `"📁 " + <tool name after "_"> + " " + <argument>`, e.g.
  "📁 list /", "📁 events 2026-12-21", "📁 accounts /". The verb is an untranslated fragment of an internal name, the
  folder emoji also stands for mail, calendar and chat history, and "/" appears when there is no argument.
  Proposal: one translated label per tool group ("Calendar: %1", "Mail: %1", "Folder %1: %2", "Chats: %1") passed in
  through `webToolLabels()` (`ChatPage` 1040-1047); the collapsed line should not be called "Web-Tools used" when the
  calls were mail or calendar.
- **Silent failures [code]:** a note beyond the memory limit is discarded without a word (`AssistantMemoryPage` 36-37);
  a task chosen while an answer runs is not sent (`ChatPage` 704-706); a scheduled task whose provider is gone is
  skipped with a log line only (`harbour-sailorAI.qml`, `runDueAssistantTasks`). Proposal: `Notices.show(text)` — public
  (`plugins.qmltypes:1187-1189`), used by `jolla-clock/pages/MainPage.qml:78`.
- **Status texts:** "AI is thinking..." / "AI is responding..." float above the input (`ChatPage` 2013-2038); the second
  pulses in opacity forever. During tool rounds nothing says which round of how many.
- **Interruptions [assessment]:** a memory proposal pushes a dialog while the answer is still streaming
  (`ChatPage` 719-738), and a scheduled task pushes a chat page while the user looks at the list
  (`harbour-sailorAI.qml`, only `pageStack.depth === 1` is checked). Both take the screen away without a touch.
  Proposal: show the proposal as a button under the answer ("Remember this?") and announce a due task with a notice
  or a highlighted row instead of opening it.
  (Memory part done Dec 22, 2026: note proposals are cards in the chat and in "To review", no dialog; see docs/ASSISTANT.md "Memory".)

### F11. Deleting: gaps and inconsistencies — annoying
[code]
- Earlier assistant days are plain `BackgroundItem`s (`AssistantTab` 263-285): no delete, no export, no rename.
- Assistant tasks in the Assistant tab can be run and edited but not deleted (224-233).
- Tap on a task: runs it in the Assistant tab (222), opens its history in the Tasks tab (`TasksTab` 85). A run costs
  tokens and cannot be stopped (F4). Proposal: same behaviour in both, play button to run.
- Words: "Delete" (chats, tasks, runs, providers, messages) and "Remove" (folders, notes). Remorse: `remorseAction`
  with own text in some places, `remorseDelete` in others, 5 s for providers and the default elsewhere. Works, but
  pick one word and one form.
- "Deleting task" does not say that its runs reappear as normal chats (documented in `CLAUDE.md`).
- The remove button on an image preview is `Theme.iconSizeSmall` square (`ChatPage` 2116-2123), far below the
  `itemSizeSmall` that `IconButton` uses by default (`IconButton.qml:53-54`), and tinted `errorColor`.

### F12. Adding a folder takes four screens — annoying
**Where [code]:** `AssistantFoldersPage` pulley → `FolderTypePage` → `FolderEditDialog` → `FolderPickerPage` /
`NextcloudFolderPage` (+ QR scan page), then back and Save.
- The dialog asks for the **name first**, although it is filled from the chosen folder if empty (146-150, 203-207).
- "Test access" is optional and below the fold for Nextcloud; a wrong app password is found only in the chat.
- The type page exists for two choices.

**Proposal:** two pulley entries "Add device folder" / "Add Nextcloud folder" (the type page goes). Device: open the
folder picker at once, then the dialog with name pre-filled. Nextcloud: order login (QR first) → Choose folder →
name → switches; run the access test automatically when the folder is chosen and show the result next to it.
Reuses existing strings except the two pulley entries.

### F13. Task editor — polish
[code] `TaskEditPage.qml`
- Daily time is a free text field with the format in its label (99-109). `TimePickerDialog` exists (`qmldir:60`);
  a `ValueButton` "Daily at" with "Not scheduled" would remove the validation and the long label.
- The label "Run daily at (HH:MM, only while the app is running)" is a `TextField` label, one line; it will be cut in
  de/fr/fi. [assessment] Move the condition to a description line.
- Web search / auto-fetch combos stay visible for assistant tasks, without saying how they combine with assistant tools.
- Model "Not set" can be saved (`canAccept` checks only name and prompt); the task then shows "No model" in red in the
  list and cannot run.

### F14. Tab host details — polish
- **Two headers [code]:** strip label "Tasks" and `PageHeader` "Tasks" directly below (same for Assistant; Chats shows
  "SailorAI / Conversations"). Fix B removes the second.
- **Wrap-around [device]:** `SlideshowView` is a `PathView` (`SlideshowView.qml`), so swiping right on Chats lands on
  Assistant. Whether that is wanted with three tabs is a matter of taste.
- **Icons [code/assessment]:** the strip uses plain `Image` (`TabHeader.qml` 58-63); Silica's own `TabButton` uses
  `HighlightImage` (`TabButton.qml:111-116`), which follows the ambience colours. On a light ambience the icons may
  stay white. `icon-m-repeat` for Tasks suggests "repeat", and the chat list marks task runs with "⟳" as well.
- **Reload [code]:** every tab change reloads tasks and assistant days from the database (429-435), and
  `AssistantTab.reload()` queries the days twice (32, 38).
- **`TaskRunsPage` [code]:** `section.delegate` shows the raw key (`text: section`), so headers read "today",
  "this_week", "month:2026-11" in every language; the host already has `sectionLabel()`.

### F15. Text length and truncation — polish
[code]
- `Label`s inside a `Row` without width cannot elide: provider/model line in `ChatsTab` 191-204 (has `elide` but no
  width) and `TasksTab` 113-121. Long model names run under the badge or off the screen.
- `TasksTab` shows three lines in `itemSizeLarge` (name, prompt, model + runs); tight with larger fonts. [assessment]
- Descriptions in Settings → Assistant are up to three sentences each; four of them in a row push the compaction
  options far down.
- `AssistantTab.dayTitle()` stores "Assistant Mon 21.12.2026" as the conversation name in the UI language of the day
  it was created; earlier days keep that language.

### F16. Landscape — polish
[device/code] Pages default to portrait (`ApplicationWindow.qml:107`, `Page.qml:111`); only `ChatPage` sets
`Orientation.All` (line 16). Every page or dialog opened from a landscape chat (table view, tool log, sources, task
run, model picker, export) turns the screen back to portrait. The table view is the one that profits most from
landscape. Proposal: `allowedOrientations: Orientation.All` on `TableViewDialog`, `ToolLogDialog`, `SourcesDialog`
first (no strings).

### F17. Colour and accessibility — polish
[code], judgement [assessment]
- Error bubble: hard-coded `"white"` text on `Theme.errorColor` (`ChatPage` 1747, 1782, 1896); not ambience-aware.
- Own messages: `Theme.highlightColor` text on a `highlightBackgroundColor` bubble at 0.6 (1746, 1781): two tints of
  the same hue, likely low contrast.
- On/off only by opacity (F3); provider state only by glyph and colour ("✓ ⚠ ⚷ ✗ ○", `SettingsPage` 429-449; "⚠" means
  "checking", not a warning).
- Emoji as icons ("📱", "☁", "📁", "🔍", "📄", "📚", "⟳", "▶") depend on the emoji font and ignore the theme colour.
  Theme icons that exist on the device: `icon-m-device`, `icon-m-folder`, `icon-m-mail`, `icon-m-date`, `icon-m-note`,
  `icon-m-history`.

### F18. Enter sends the message — unverified, worth one test
[code] `ChatPage` 2161-2172 sends on Return unless Shift is held. If the on-screen keyboard delivers Return as a key
event, a line break cannot be typed on the phone. If it does, either drop the handler or set
`EnterKey.iconSource: "image://theme/icon-m-enter-accept"` so the key shows what it does.

## 4. Proposed information architecture

**Chats** (tab 1)
- One tap: open a chat, New chat, Describe photo, Translate photo.
- Pulley: Settings · Show/Hide task runs · New chat with model….
- Row menu: Rename, Export, Delete (as today).

**Tasks** (tab 2)
- One tap: play button runs; row tap opens the task (history + prompt), same everywhere.
- Pulley: Settings · New task.
- Row menu: Edit, Delete. Assistant tasks carry a small marker and their time ("daily 07:30").

**Assistant** (tab 3), top to bottom
1. **Today** — opens today's chat.
2. **Sources** — one row, one line of state, e.g. "Calendar · Mail · 2 folders · Chats off · 5 notes"; tap opens
   *Assistant settings*. With nothing switched on: "Nothing switched on yet — tap to choose what the assistant may read".
   This row is also the first-run guidance.
3. **Tasks** — assistant tasks with play button; if none: "Set up the morning briefing".
4. **Earlier days** — with Delete / Export in the row menu.
- Pulley: Settings · Assistant settings · New assistant task.

**Assistant settings** (own page, reached from the Sources row, the pulley and Settings)
- *What the assistant may read*: Calendar (switch; below it "Allow creating events"), Mail (switch), Chat history
  (switch), Folders (row with count → folder list), each switch with one short line.
- *What it remembers*: Notes (row with "5 notes, 310 of 2 000 characters" → notes page), Summary of the previous day.
- *Long conversations*: the two compaction options.
- One shared sentence on top instead of one per switch: "Everything the assistant reads is sent to the AI provider of the chat."

**Chat page**
- Header: title, model (tap to change).
- Input row: attach · task (assistant only) · send/stop.
- Pulley: Settings · Chat options (web search, auto-fetch, Markdown, date/time; each marked "this chat" or "all chats") · Export chat.

**Settings**: Providers · Model for new chats · rows to Chat, Web tools, Assistant, Diagnostics, About.

## 5. Implementation plan

Conflict risk refers to the work running now in `ChatPage.qml`, `SimpleDatabase.qml`, `SettingsPage.qml`.

| # | Step | Files | New strings | Conflict risk | Check on the device |
|---|---|---|---|---|---|
| 1 | Pulley from the top edge (F1, sketch B); drop the tab `PageHeader`s | `ConversationListPage.qml`, `ChatsTab.qml`, `TasksTab.qml`, `AssistantTab.qml` | none (two strings fall away) | none | In each tab pull down from the middle of the list: the menu comes from the screen edge and the strip moves down with the list. Swipe through all three tabs. Scroll the chat list down and back. Minimise the app: the cover count is right. Open a chat and go back: list refreshed. |
| 2 | `TaskRunsPage` section headers via `sectionLabel()`; widths for the labels in rows (F14, F15); `Orientation.All` for the three viewers (F16) | `TaskRunsPage.qml`, `ChatsTab.qml`, `TasksTab.qml`, three dialogs | none new, but `sectionLabel()` lives in the tab host, which `TaskRunsPage` cannot reach: either pass the label function in, or copy the strings (new context: harvest de/fr/fi) | none | Task with runs: headers read "Today" / month names. A chat with a long model name: the line fades instead of running out. Table view from a landscape chat stays landscape. |
| 3 | Pulley contents per tab; About into Settings; "New chat with model…" (F7) | three tab files, `SettingsPage.qml` (one pulley entry) | 2-3 | low (`SettingsPage.qml`, pulley only) | Each tab's pulley shows only its own entries; About opens from Settings. |
| 4 | Assistant settings page: move the Assistant block out of Settings, add Sources row to the Assistant tab (F6, F8, section 4) | new `AssistantSettingsPage.qml`, `SettingsPage.qml` (block removed, one row added), `AssistantTab.qml` | about 6; the moved strings change context — harvest translations first | **high** in `SettingsPage.qml`: do it after the compaction work is committed | Switch mail off: the Sources row in the tab says so at once after going back. |
| 5 | First-run state without provider (F2) | `ChatsTab.qml` | 2 | none | Fresh data dir or all providers deleted: a button leads to Settings. |
| 6 | Feedback with `Notices.show` for the three silent failures (F10) | `AssistantMemoryPage.qml`, `harbour-sailorAI.qml`, `ChatPage.qml` (2 lines) | 3 | low | Fill the notes to the limit and add one more: a notice appears. |
| 7 | Assistant tab: delete/export for days, delete for tasks, same tap behaviour as Tasks tab (F11) | `AssistantTab.qml` | 0-1 ("Deleting day") | none | Long-press an earlier day. |
| 8 | Translated tool lines per source (F10) | `ApiAbstraction.js` (both copies: `api-abstraction-layer/src/js/` and `qml/js/`), `ChatPage.qml` (`webToolLabels`), `MarkdownRenderer.js` | 4-5 | medium (`ChatPage.qml`) | Ask the assistant for today's events: the line reads "Calendar: …" in the UI language. |
| 9 | Task start as a list page, tap = run (F5) | `TaskRunDialog.qml` → page, `ChatPage.qml` (`chooseTask`) | 2 | **high**: this is what the other agent changes now; align first | Play in an assistant chat, tap a task: it runs without a second confirmation. |
| 10 | Input row: attach / task / send-stop, toggles to "Chat options" (F3) | `ChatPage.qml`, new `ChatOptionsPage.qml` | about 6 | **high** | Row shows three icons; options page toggles web search for the next message. |
| 11 | Stop a running answer (F4) | `ApiAbstraction.js` (both copies), `ChatPage.qml` | 0-1 | high | Start a long answer, tap stop: text so far stays, input is free again. |
| 12 | Add-folder flow (F12), time picker in the task editor (F13), wording (F9) | `AssistantFoldersPage.qml`, `FolderEditDialog.qml`, `FolderTypePage.qml` (removed), `TaskEditPage.qml`, `.ts` files | 3-4 plus rewordings | none | Add a device folder: picker opens directly, name is pre-filled. |
| 13 | Settings into sub-pages (F8, rest) | `SettingsPage.qml`, new pages | few, many moved | high | — |

Steps 1, 2, 5 and 7 are independent of the running work and can start now.
**Status (Dec 21, 2026, 🤖):** steps 1 (sketch B, public API; strip scrolls away with the list), 2, 5 and 7 are
implemented but not yet checked on the device. Opal (repository `opal-tabs`, there is no `opal-tabbar`) was not used:
its files carry an additional "NO-AI" licence condition and the project forbids AI-generated contributions. Every step with strings ends with the
`lupdate-qt5 -recursive` run and the `type="unfinished"` gate from `CLAUDE.md`.
**Status (Dec 21, 2026, 🤖), second block:** steps 3, 4, 12 and 13 are implemented but not yet checked on the device.
Pulleys per tab (Chats: Settings · Show/Hide task runs · New chat with model…; Tasks: Settings · New task; Assistant:
Settings · Assistant settings · New assistant task); About is the last row of Settings. Settings keeps Providers (plus an
"Add provider" button) and "Model for new chats"; the rest moved to sub-pages with one line of state each: Chat, Web tools,
Assistant (`AssistantSettingsPage`), Diagnostics, About. The Assistant tab has a Sources row under Today. Folders: two
pulley entries, the device folder opens the system picker at once (name pre-filled), the Nextcloud dialog asks login →
folder → name, and the access test runs after a folder is chosen; `FolderTypePage` is gone. Task editor: "Run every
day" switch plus Silica `TimePickerDialog`, still stored as `HH:MM`; F9 wording in the touched files. All
`ConfigurationValue` keys and defaults are unchanged.

**Status (Dec 21, 2026, 🤖), third block:** steps 6, 8, 9, 10 and 11 are implemented but not yet checked on the device;
decisions Q3 (chat's model), Q4 (scheduled task only with the Assistant tab or today's chat in front, else notice + "Due now") and
Q5 (tap opens, play runs) applied. Input row: attach · task · send/stop; the four toggles are on `ChatOptionsPage` (pulley "Chat options").
Stop uses a per-generation cancel token in `ApiAbstraction.js`. Task start: `TaskPickerPage` (tap runs) plus `TaskRunDialog` as the
editing step. Assistant tool lines: "🔧 " + translated text, folded like the web-tool log; old "📁" lines stay visible and are still
stripped by compaction. The tool-log dialog still shows the 📄 icon for assistant rows (`ToolLogDialog.qml` not changed).
"Advanced LLM Parameters" and `AdvancedSettingsDialog.qml` are removed.

**Status (Dec 21, 2026, 🤖), to-do list:** the strip has **four tabs** now (Chats · Tasks/Aufgaben · Assistant · To-dos,
icon `icon-m-acknowledge`). `TabHeader.qml` gives each label the tab's width minus a small margin and lets the font shrink to fit
(`fontSizeMode: Text.HorizontalFit`, down to `fontSizeTiny`); before, the label's width was bound to the column's (the icon's)
and a long label ran into its neighbours. Existing labels were not shortened (the longest are fr "Discussions" and fi
"Keskustelut"; they shrink). Not checked on the device.

## 6. Open questions

- **Q1. Should the tab strip stay pinned while a list is scrolled?** Pinned is what the stock apps do, but needs an
  opaque background colour that Silica exposes only through an underscore property or the private `TabView`.
  *Recommendation:* start with the strip scrolling away (sketch B as written, public API only); if that annoys in the
  long chat list, pin it with `__silica_applicationwindow_instance._backgroundColor` as its background.
- **Q2. Is `import Sailfish.Silica.private 1.0` acceptable in this app?** It would allow candidate A (the real
  `TabView`). The app already needs `Privileged`, `Nemo.Email` and `org.nemomobile.calendar`, so it is not a new class
  of dependency, but private types can change with any OS update. *Recommendation:* no, stay with B.
- **Q3. When a task is started inside an assistant chat, whose model applies?** Today the chat's (the task's is
  ignored silently). *Recommendation:* keep the chat's model, and say so in the task list of F5.
- **Q4. May a scheduled task open a chat by itself?** *Recommendation:* run it only when the Assistant tab or today's
  chat is in front, otherwise show a notice and mark the task row as due.
- **Q5. Should tapping an assistant task run it at once?** *Recommendation:* no; tap opens, the play button runs, in
  both tabs.
- **Q6. German term for the Tasks tab: "Tasks" or "Aufgaben"?** *Recommendation:* "Aufgaben", as the dialogs already say.
