// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Single home for the task-run contract, shared by TasksPage, TaskRunsPage and ReviewPage.
// Claude Generated.
.pragma library

// Open a fresh ChatPage that auto-sends the task's prompt on the task's model.
//
// opener is the app window: app.openChat(props) creates the page as an object and pushes it
// (keep generating, see CLAUDE.md), so the run goes on when the user leaves the chat. Returns
// the page (or null).
//
// Every value goes in the props object, NOT assigned afterwards: object properties are
// applied at creation, before Component.onCompleted runs, so loadAliases() sees the
// task's selection and its early return keeps it. Assigning after the push would be too
// late here, because the run auto-sends inside onCompleted and would go out on the wrong model.
//
// conversationId is 0 on purpose: the prefill/auto-send gates all require <= 0, and lazy
// creation stamps kind='task'+task_id at first send. For the assistant day conversation
// (id > 0) a page that is still answering there is reused (app.openChat): the prompt then goes
// through that page's task start, which refuses with a notice while the answer runs.
//
// options (optional, Claude Generated): handed to opener.openChat; { background: true } makes the
// page without pushing it (scheduled background run, decision "A" of Dec 22, 2026; the registry
// refuses when the conversation already has a live page and returns null).
function runTask(opener, db, task, unattended, options) {
    if (!task || task.id <= 0) return null;
    db.touchTaskRun(task.id);
    var stamp = Qt.formatDateTime(new Date(), "dd.MM.yyyy hh:mm");
    if (task.assistant === 1) {
        // Assistant task: the prompt goes into today's assistant conversation, which keeps the
        // day's context, and runs with the assistant's tools. An unattended (scheduled) run gets
        // read tools only. The conversation exists already (id > 0), so ChatPage's auto-send
        // gate accepts assistantMode. Claude Generated
        var now = new Date();
        if (task.dest === "own") {
            // Own conversation (a task run, listed with the task's runs) that still has the assistant's tools
            return opener.openChat({
                "conversationId": 0,
                "conversationName": task.name + " — " + stamp,
                "taskId": task.id,
                "assistantMode": true,
                "unattended": unattended === true,
                "initialPrompt": task.prompt,
                "initialDisplay": "▶ " + task.name,
                "selectedAliasId": task.provider_alias,
                "selectedModel": task.model_name,
                "autoSendText": true,
                "taskWebSearch": task.web_search === undefined ? -1 : task.web_search,
                "taskAutoWebFetch": task.auto_web_fetch === undefined ? -1 : task.auto_web_fetch
            }, options);
        }
        var day = Qt.formatDate(now, "yyyy-MM-dd");
        var convId = db.findOrCreateAssistantDay(day, "Assistent " + Qt.formatDate(now, "ddd dd.MM.yyyy"));
        if (convId <= 0) return null;
        return opener.openChat({
            "conversationId": convId,
            "conversationName": "Assistent " + Qt.formatDate(now, "ddd dd.MM.yyyy"),
            "assistantMode": true,
            "unattended": unattended === true,
            "initialPrompt": task.prompt,
            "initialDisplay": "▶ " + task.name,
            "selectedAliasId": task.provider_alias,
            "selectedModel": task.model_name,
            "autoSendText": true,
            "taskWebSearch": task.web_search === undefined ? -1 : task.web_search,
            "taskAutoWebFetch": task.auto_web_fetch === undefined ? -1 : task.auto_web_fetch
        }, options);
    }
    return opener.openChat({
        "conversationId": 0,
        "conversationName": task.name + " — " + stamp,
        "initialPrompt": task.prompt,
        "selectedAliasId": task.provider_alias,
        "selectedModel": task.model_name,
        "taskId": task.id,
        "autoSendText": true,
        "taskWebSearch": task.web_search === undefined ? -1 : task.web_search,
        "taskAutoWebFetch": task.auto_web_fetch === undefined ? -1 : task.auto_web_fetch
    }, options);
}
