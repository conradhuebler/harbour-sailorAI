// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// To-do tools for the assistant: todo_list / todo_add / todo_done / todo_reopen, over the
// app's own `todos` table (docs/ASSISTANT.md "To-dos"). Trust model (maintainer's decision,
// Dec 21, 2026):
//   - todo_add in an attended chat adds an open item with origin "assistant" (badge in the tab,
//     the user deletes it with one action); in an unattended run (scheduled task) the item is
//     only "proposed" and waits in the tab's Suggested section for Accept or Dismiss.
//   - todo_done never marks anything done: it sets the "assistant suggests: done" flag and the
//     user accepts or rejects it in the To-dos tab.
//   - todo_reopen makes a done item open again (it becomes visible, nothing is lost); not
//     offered in unattended runs.
//   - There is no tool to edit or delete items.
//   - A to-do may have a due time ('HH:MM', only with a due date); the app then notifies the
//     user at that time (harbour-sailorAI.qml + TodoReminders.js), if to-do notifications are on.
// Provider functions come from ChatPage as cfg.todos and are synchronous (app.database):
//   { enabled, unattended, list(which, limit), get(id), add({ title, notes, due, due_time, source, status }),
//     markDone(id), reopen(id), today (optional 'YYYY-MM-DD', for tests),
//     remindersOn (bool: the "To-dos" notification switch; undefined = unknown) }
// Included into LLMApi.js's scope via Qt.include. Claude Generated.

var TODO_TITLE_MAX = 200;
var TODO_NOTES_MAX = 2000;
var TODO_SOURCE_MAX = 200;
var TODO_LIST_DEFAULT = 30;
var TODO_LIST_MAX = 100;

function todoToolDefinitions(todos) {
    if (!todos || !todos.enabled) return [];
    var tools = [
        { type: "function", function: {
            name: "todo_list",
            description: "List the user's to-dos. Open items come sorted by due date and time (items without a date last); "
                         + "each line has the id, the due date (and due time, if set), the title and marks such as \"added by assistant\" or \"you suggested done\".",
            parameters: { type: "object", properties: {
                status: { type: "string", enum: ["open", "done", "all"], description: "open (default; includes your suggestions the user has not accepted yet), done (most recent first) or all." },
                limit: { type: "number", description: "How many items, 1-" + TODO_LIST_MAX + ". Default " + TODO_LIST_DEFAULT + ".", default: TODO_LIST_DEFAULT }
            }, required: [] } } },
        { type: "function", function: {
            name: "todo_add",
            description: "Add an item to the user's to-do list, when the user asks you to note something or when a mail or chat clearly "
                         + "asks the user to do something. Check todo_list first to avoid duplicates. "
                         + (todos.unattended ? "In this run the item is only a suggestion; the user decides whether to keep it."
                                             : "The item is marked as added by you; the user can delete it."),
            parameters: { type: "object", properties: {
                title: { type: "string", description: "Short action, e.g. \"Reply to Anna about the budget\" (at most " + TODO_TITLE_MAX + " characters)." },
                due: { type: "string", description: "Optional due date, YYYY-MM-DD." },
                due_time: { type: "string", description: "Optional due time HH:MM (24 h), only together with due. "
                            + "The app notifies the user at that time (if the user has switched on to-do notifications)." },
                notes: { type: "string", description: "Optional details (at most " + TODO_NOTES_MAX + " characters)." },
                source: { type: "string", description: "Optional reference where it came from, e.g. \"mail 1234\" or \"chat 56\"." }
            }, required: ["title"] } } },
        { type: "function", function: {
            name: "todo_done",
            description: "Suggest to the user that a to-do is done. This does NOT mark it done: the user confirms or rejects the suggestion in the To-dos tab.",
            parameters: { type: "object", properties: {
                id: { type: "number", description: "The to-do id (from todo_list)." }
            }, required: ["id"] } } }
    ];
    if (!todos.unattended) {
        tools.push({ type: "function", function: {
            name: "todo_reopen",
            description: "Make a done to-do open again, e.g. when the user says it is not finished after all.",
            parameters: { type: "object", properties: {
                id: { type: "number", description: "The to-do id (from todo_list with status done or all)." }
            }, required: ["id"] } } });
    }
    return tools;
}

function isTodoTool(name) {
    return typeof name === 'string' && name.indexOf("todo_") === 0;
}

function _todoPad(n) { return (n < 10 ? "0" : "") + n; }

function todoToday(todos) {
    if (todos && todos.today) return todos.today;
    var d = new Date();
    return d.getFullYear() + "-" + _todoPad(d.getMonth() + 1) + "-" + _todoPad(d.getDate());
}

// 'YYYY-MM-DD' of a real calendar day, otherwise null. Claude Generated
function todoValidDate(text) {
    var s = String(text === undefined || text === null ? "" : text).replace(/^\s+|\s+$/g, "");
    var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
    if (!m) return null;
    var y = parseInt(m[1], 10), mo = parseInt(m[2], 10), da = parseInt(m[3], 10);
    var d = new Date(y, mo - 1, da);
    if (d.getFullYear() !== y || d.getMonth() !== mo - 1 || d.getDate() !== da) return null;
    return s;
}

// 'HH:MM' (24 h, 00:00-23:59; "9:05" -> "09:05"), otherwise null. Same rule as
// TodoReminders.validTime and SimpleDatabase.todoCleanDueTime. Claude Generated
function todoValidTime(text) {
    var s = String(text === undefined || text === null ? "" : text).replace(/^\s+|\s+$/g, "");
    var m = /^(\d{1,2}):(\d{2})$/.exec(s);
    if (!m) return null;
    var h = parseInt(m[1], 10), mi = parseInt(m[2], 10);
    if (h > 23 || mi > 59) return null;
    return (h < 10 ? "0" : "") + h + ":" + m[2];
}

function _todoOneLine(s) {
    return String(s === undefined || s === null ? "" : s).replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "");
}

// One compact line per item for the model. Claude Generated
function todoFormatLine(t, today) {
    var parts = ["#" + t.id];
    if (t.status === "done") {
        parts.push("[done" + (t.done_at ? " " + _todoDay(t.done_at) : "") + "]");
    } else if (t.status === "proposed") {
        parts.push("[your suggestion, not accepted yet]");
    }
    if (t.due) parts.push("due " + t.due + (t.due_time ? " " + t.due_time : "") + (t.status !== "done" && t.due < today ? " (overdue)" : t.due === today && t.status !== "done" ? " (today)" : ""));
    parts.push(_todoOneLine(t.title));
    var marks = [];
    if (t.origin === "assistant") marks.push("added by assistant");
    if (t.done_proposed === 1 && t.status === "open") marks.push("you suggested done, waiting for the user");
    if (t.source) marks.push("source: " + _todoOneLine(t.source));
    if (marks.length) parts.push("(" + marks.join("; ") + ")");
    return parts.join("  ");
}

// What the tool result says about the reminder of a new item with a due time. Claude Generated
function _todoReminderNote(todos, dueTime) {
    if (!dueTime) return "";
    if (todos.remindersOn === false)
        return " No notification will come at that time: to-do notifications are switched off in the app's Settings → Notifications. Tell the user.";
    if (todos.remindersOn === true)
        return " The app notifies the user at that time (exactly while the app runs, otherwise at the next background check).";
    return "";
}

function _todoDay(ms) {
    var d = new Date(ms);
    return d.getFullYear() + "-" + _todoPad(d.getMonth() + 1) + "-" + _todoPad(d.getDate());
}

function _todoClamp(value, def, max) {
    var n = parseInt(value, 10);
    if (isNaN(n) || n < 1) n = def;
    return Math.min(n, max);
}

function _todoId(args) {
    var n = parseInt(args ? args.id : undefined, 10);
    return isNaN(n) || n < 1 ? 0 : n;
}

// Entry point. callback(text, isError)
function executeTodoTool(todos, name, args, callback) {
    if (!todos || !todos.enabled) { callback("The to-do list is not enabled in Settings → Assistant.", true); return; }
    args = args || {};
    var today = todoToday(todos);
    if (name === "todo_list") {
        var status = String(args.status || "open");
        if (status !== "open" && status !== "done" && status !== "all") {
            callback("Unknown status \"" + status + "\". Use open, done or all.", true);
            return;
        }
        var limit = _todoClamp(args.limit, TODO_LIST_DEFAULT, TODO_LIST_MAX);
        var items = [];
        // one more than shown, to know whether items were left out
        if (status !== "done") items = items.concat(todos.list("open", limit + 1), todos.list("proposed", limit + 1));
        if (status !== "open") items = items.concat(todos.list("done", limit + 1));
        var more = items.length > limit;
        items = items.slice(0, limit);
        if (!items.length) {
            callback(status === "done" ? "No done to-dos." : status === "all" ? "The to-do list is empty." : "No open to-dos.", false);
            return;
        }
        var lines = items.map(function(t) { return todoFormatLine(t, today); });
        if (more) lines.push("[more items not shown; raise limit]");
        callback("Today is " + today + ".\n" + lines.join("\n"), false);
    } else if (name === "todo_add") {
        var title = _todoOneLine(args.title);
        if (!title) { callback("todo_add needs a title.", true); return; }
        if (title.length > TODO_TITLE_MAX) { callback("The title is too long (" + TODO_TITLE_MAX + " characters at most); put details into notes.", true); return; }
        var notes = args.notes === undefined || args.notes === null ? "" : String(args.notes).replace(/^\s+|\s+$/g, "");
        if (notes.length > TODO_NOTES_MAX) { callback("The notes are too long (" + TODO_NOTES_MAX + " characters at most).", true); return; }
        var source = _todoOneLine(args.source);
        if (source.length > TODO_SOURCE_MAX) { callback("The source is too long (" + TODO_SOURCE_MAX + " characters at most).", true); return; }
        var due = "";
        if (args.due !== undefined && args.due !== null && String(args.due).replace(/\s+/g, "") !== "") {
            due = todoValidDate(args.due);
            if (!due) { callback("Invalid due date \"" + args.due + "\". Use YYYY-MM-DD.", true); return; }
        }
        var dueTime = "";
        if (args.due_time !== undefined && args.due_time !== null && String(args.due_time).replace(/\s+/g, "") !== "") {
            if (!due) { callback("due_time needs a due date (due, YYYY-MM-DD) as well.", true); return; }
            dueTime = todoValidTime(args.due_time);
            if (!dueTime) { callback("Invalid due time \"" + args.due_time + "\". Use HH:MM in 24-hour format (00:00-23:59).", true); return; }
        }
        var existing = todos.list("open", -1).concat(todos.list("proposed", -1));
        for (var i = 0; i < existing.length; i++) {
            if (_todoOneLine(existing[i].title).toLowerCase() === title.toLowerCase()) {
                callback("Not added: an open to-do with this title already exists: " + todoFormatLine(existing[i], today), false);
                return;
            }
        }
        var st = todos.unattended ? "proposed" : "open";
        var id = todos.add({ title: title, notes: notes, due: due, due_time: dueTime, source: source, status: st });
        if (!(id > 0)) { callback("The to-do could not be saved.", true); return; }
        var dueText = due ? " (due " + due + (dueTime ? " at " + dueTime : "") + ")" : "";
        callback(st === "proposed"
                 ? "Suggested to-do #" + id + " \"" + title + "\"" + dueText
                   + ". It is not on the list yet: the user sees it under Suggested and decides whether to keep it."
                   + (dueTime ? " There is no reminder unless the user accepts it." : "")
                 : "Added to-do #" + id + " \"" + title + "\"" + dueText + "." + _todoReminderNote(todos, dueTime), false);
    } else if (name === "todo_done" || name === "todo_reopen") {
        var tid = _todoId(args);
        if (!tid) { callback(name + " needs the numeric to-do id (from todo_list).", true); return; }
        var item = todos.get(tid);
        if (!item) { callback("There is no to-do #" + tid + ".", true); return; }
        if (name === "todo_done") {
            if (item.status === "done") { callback("To-do #" + tid + " is already done.", false); return; }
            if (item.status === "proposed") { callback("To-do #" + tid + " is your own suggestion the user has not accepted yet; it cannot be done.", true); return; }
            if (item.done_proposed === 1) { callback("You already suggested that #" + tid + " is done; the user has not confirmed yet.", false); return; }
            if (!todos.markDone(tid)) { callback("The suggestion could not be saved.", true); return; }
            callback("Suggested to the user that #" + tid + " \"" + _todoOneLine(item.title) + "\" is done. It is NOT marked done: "
                     + "the user must confirm it in the To-dos tab. Say so in your answer.", false);
        } else {
            if (todos.unattended) { callback("todo_reopen is not available in a scheduled run.", true); return; }
            if (item.status !== "done") { callback("To-do #" + tid + " is not done (it is " + item.status + ").", false); return; }
            if (!todos.reopen(tid)) { callback("The to-do could not be reopened.", true); return; }
            callback("Reopened to-do #" + tid + " \"" + _todoOneLine(item.title) + "\"; it is open again.", false);
        }
    } else {
        callback("Unknown to-do tool: " + name, true);
    }
}
