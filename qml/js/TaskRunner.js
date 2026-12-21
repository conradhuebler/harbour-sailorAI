// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Single home for the task-run contract, shared by TasksPage, TaskRunsPage and ReviewPage.
// Claude Generated.
.pragma library

// Push a fresh ChatPage that auto-sends the task's prompt on the task's model.
//
// Every value goes in the push object, NOT assigned afterwards: object properties are
// applied at creation, before Component.onCompleted runs, so loadAliases() sees the
// task's selection and its early return keeps it. Assigning after the push (the pattern
// ConversationListPage uses for a chat the user then types into) would be too late here,
// because the run auto-sends inside onCompleted and would go out on the wrong model.
//
// conversationId is 0 on purpose: the prefill/auto-send gates all require <= 0, and lazy
// creation stamps kind='task'+task_id at first send.
function runTask(pageStack, db, task, unattended) {
    if (!task || task.id <= 0) return;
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
            pageStack.push(Qt.resolvedUrl("../pages/ChatPage.qml"), {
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
            });
            return;
        }
        var day = Qt.formatDate(now, "yyyy-MM-dd");
        var convId = db.findOrCreateAssistantDay(day, "Assistent " + Qt.formatDate(now, "ddd dd.MM.yyyy"));
        if (convId <= 0) return;
        pageStack.push(Qt.resolvedUrl("../pages/ChatPage.qml"), {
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
        });
        return;
    }
    pageStack.push(Qt.resolvedUrl("../pages/ChatPage.qml"), {
        "conversationId": 0,
        "conversationName": task.name + " — " + stamp,
        "initialPrompt": task.prompt,
        "selectedAliasId": task.provider_alias,
        "selectedModel": task.model_name,
        "taskId": task.id,
        "autoSendText": true,
        "taskWebSearch": task.web_search === undefined ? -1 : task.web_search,
        "taskAutoWebFetch": task.auto_web_fetch === undefined ? -1 : task.auto_web_fetch
    });
}
