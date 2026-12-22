// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// What the scheduler does with ONE due assistant task (docs/ASSISTANT.md "Tasks in the
// assistant"). Pure functions, no QML, no database, no logging: harbour-sailorAI.qml
// (runDueAssistantTasks) collects the state, calls decide() and carries out the answer.
// Decision "A" of Dec 22, 2026: a scheduled task with "Start in the background" on starts at its
// time while the app process lives, even when neither the Assistant tab nor today's assistant
// chat is in front. With the switch off the old rule (decision Q4) applies unchanged.
// Claude Generated.
.pragma library

// After this many failed scheduled runs on one day, no further background start that day
// (the tasks then wait for the user as before): no loop of paid requests.
var MAX_FAILURES_PER_DAY = 2;

// "Start in the background" of a task row. The column `background` is NULL for every task made
// before it existed: NULL counts as ON for an assistant task with a schedule (so the existing
// morning briefing is covered); only an explicit 0 turns it off. Claude Generated
function backgroundOn(task) {
    if (!task || task.assistant !== 1 || !task.schedule) return false;
    var b = task.background;
    if (b === undefined || b === null || b === "") return true;
    return !(b === 0 || b === "0" || b === false);
}

// state:
//   task            the due task row ({ id, name, dest, schedule, last_auto_day, background, assistant })
//   day             today 'YYYY-MM-DD'
//   front           "tab" (Assistant tab in front), "chat" (today's assistant chat in front) or ""
//   appActive       the app window is in front. It does not change the decision (a background
//                   start is the same with the app minimised or with e.g. Settings in front);
//                   the caller only keeps notices for later when it is false
//   providerOk      the task's provider alias is configured (the only check of the old rule)
//   modelOk         the task names a model (checked for a background start only; false = skip)
//   chatBusy        front "chat": that chat generates or its input is not empty / a start is pending
//   dayBusy         today's assistant conversation has a live page (generating, or open somewhere
//                   on the page stack): a background run into it must wait
//   runBusy         another scheduled run is still going (background: only one at a time)
//   failuresToday   failed scheduled runs today
// Returns { action, reason }:
//   action "skip"       the task is not started today (it is marked as run; reason says why)
//          "wait"       not now; the next tick decides again (the task stays due)
//          "inChat"     run in the open chat in front (old rule)
//          "open"       open its chat in front and run it there (old rule)
//          "background" start it unattended without touching the page stack (new rule)
//   reason short English token for the log and the tests
// Claude Generated
function decide(state) {
    var s = state || {};
    var t = s.task || {};
    if (!t.id) return { action: "skip", reason: "no-task" };
    if (t.last_auto_day && t.last_auto_day === s.day) return { action: "skip", reason: "ran-today" };
    // In front: the old rule (decision Q4), unchanged
    if (s.front === "chat" && t.dest !== "own") {
        if (s.chatBusy) return { action: "wait", reason: "chat-busy" };
        return { action: "inChat", reason: "chat-in-front" };
    }
    if (s.front === "tab" || s.front === "chat") {
        if (!s.providerOk) return { action: "skip", reason: "no-provider" };
        return { action: "open", reason: "assistant-in-front" };
    }
    // Nothing of the assistant in front
    if (!backgroundOn(t)) return { action: "wait", reason: "not-in-front" };
    // Too many failed runs today: back to the old rule (waits for the user)
    if ((s.failuresToday || 0) >= MAX_FAILURES_PER_DAY) return { action: "wait", reason: "failed-today" };
    // One background run at a time (also not next to a scheduled run started in front)
    if (s.runBusy) return { action: "wait", reason: "run-busy" };
    if (!s.providerOk || s.modelOk === false) return { action: "skip", reason: "no-provider" };
    if (t.dest !== "own" && s.dayBusy) return { action: "wait", reason: "day-busy" };
    return { action: "background", reason: "background" };
}

// Failure counter of the day, stored as "YYYY-MM-DD|n" (another day counts as 0). Claude Generated
function failuresOn(stored, day) {
    var m = /^(\d{4}-\d{2}-\d{2})\|(\d+)$/.exec(String(stored || ""));
    if (!m || m[1] !== day) return 0;
    return parseInt(m[2], 10);
}

function addFailure(stored, day) {
    return day + "|" + (failuresOn(stored, day) + 1);
}
