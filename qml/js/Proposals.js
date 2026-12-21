// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Proposal cards (docs/ASSISTANT.md "Action levels and proposal cards"): what the assistant
// proposes instead of doing it (today only calendar events, kind 'event'). The row lives in the
// proposals table of components/SimpleDatabase.qml; the card (components/ProposalView.qml) and the
// "To review" page call the functions here through LLMApi (Qt.include, after CalendarTools.js,
// whose calendarWriteTarget / calendarEventFromArgs are reused, so accepting a card goes through
// exactly the checks of the direct tool).
//
// db: { getProposal(id), setProposalStatus(id, status, result, fromStatuses) -> bool (a conditional
//       UPDATE: changes the row only while its status is one of fromStatuses),
//       updateProposalPayload(id, payload) -> bool }
// cal: as CalendarTools.js (enabled, writeAllowed, writeNotebook, notebooks(), create(ev, cb)),
//      built from the settings at the time of the tap.
// Claude Generated.

var PROPOSAL_OPEN_STATES = ["pending", "failed"];   // still waiting for the user

// Claude Generated: true while the user can still act on the proposal (Add / Change / Dismiss)
function proposalIsOpen(p) {
    return !!p && PROPOSAL_OPEN_STATES.indexOf(p.status) >= 0;
}

// Claude Generated: the "To review" rows of open proposals ([{ kind, id, title, detail, due, item }],
// same shape as the other kinds of app.pendingActions()), oldest first
function proposalReviewRows(list) {
    var out = [];
    (list || []).forEach(function(p) {
        if (!proposalIsOpen(p)) return;
        var pl = p.payload || {};
        if (p.kind === "event") {
            out.push({ kind: "proposal-event", id: p.id, title: String(pl.title || ""),
                       detail: String(pl.calendarName || ""), due: String(pl.start || "").replace("T", " "), item: p });
        }
    });
    out.sort(function(a, b) { return (a.item.created_at || 0) - (b.item.created_at || 0) || a.id - b.id; });
    return out;
}

// Claude Generated: start of an event payload as a Date, null if invalid
function proposalEventStart(payload) {
    var s = _calParse(payload ? payload.start : "");
    return s ? s.date : null;
}

// Claude Generated: true when the event starts before `now` (the card says so; adding is still allowed)
function proposalEventInPast(payload, now) {
    var s = proposalEventStart(payload);
    return !!s && s.getTime() < (now ? now.getTime() : Date.now());
}

// Claude Generated: the user taps "Add to calendar". Re-checks everything now (switches, chosen
// calendar exists and is writable, event fields), claims the row atomically (pending/failed ->
// accepted, so a second tap or a second page finds it taken and does nothing), then writes it once.
// A refusal or a device failure leaves status 'failed' with the reason (the user may retry or
// dismiss). proposals.result: the calendar name when accepted, the reason (English, as the tool
// texts, without "Not added") when failed. callback(ok, text, status): text = an English line for the log.
function acceptEventProposal(db, cal, id, callback) {
    var p = db.getProposal(id);
    if (!p) { callback(false, "Proposal not found.", ""); return; }
    if (p.kind !== "event") { callback(false, "Unknown proposal kind: " + p.kind, p.status); return; }
    if (!proposalIsOpen(p)) { callback(false, "Already decided (" + p.status + ").", p.status); return; }
    var fail = function(reason) {
        // the sentence addressed to the model is not shown on the card
        reason = String(reason).replace(/\s*Tell the user so; do not create the event anywhere else\./, "");
        db.setProposalStatus(id, "failed", reason, PROPOSAL_OPEN_STATES);
        callback(false, reason, "failed");
    };
    var target = calendarWriteTarget(cal);
    if (!target.ok) { fail(target.reason); return; }
    var ev = calendarEventFromArgs(calendarProposalArgs(p.payload));
    if (!ev.ok) { fail(ev.error); return; }
    if (typeof cal.create !== 'function') { fail("The calendar is not available."); return; }
    var nb = target.notebook;
    // The claim: only one caller gets true. Claude Generated
    // result "" while the event is being written (the card shows "Adding…")
    if (!db.setProposalStatus(id, "accepted", "", PROPOSAL_OPEN_STATES)) {
        callback(false, "Already being added or decided.", "accepted");
        return;
    }
    var answered = false;
    cal.create({ title: ev.title, start: ev.start, end: ev.end, allDay: ev.allDay,
                 location: ev.location, notes: ev.notes,
                 notebookUid: String(nb.uid), notebookName: String(nb.name || "") },
               function(ok, message) {
                   if (answered) return;   // a create() that answers twice changes nothing
                   answered = true;
                   if (ok) {
                       // result of an accepted proposal = the name of the calendar it went into
                       db.setProposalStatus(id, "accepted", String(nb.name || ""), ["accepted"]);
                       callback(true, "Added to \"" + nb.name + "\".", "accepted");
                   } else {
                       var reason = message || "The calendar did not save the event.";
                       db.setProposalStatus(id, "failed", reason, ["accepted"]);
                       callback(false, reason, "failed");
                   }
               });
}

// Claude Generated: the user taps "Dismiss" (only an open proposal). true when it changed.
function dismissProposal(db, id) {
    return db.setProposalStatus(id, "dismissed", "", PROPOSAL_OPEN_STATES);
}

// Claude Generated: the user changed the event in the dialog. args = calendar_create arguments
// ({ title, start, end, all_day, location, notes }); the calendar stays the one shown. Only an
// open proposal; it becomes 'pending' again. Returns { ok, error }.
function updateEventProposal(db, id, args) {
    var p = db.getProposal(id);
    if (!p || p.kind !== "event") return { ok: false, error: "Proposal not found." };
    if (!proposalIsOpen(p)) return { ok: false, error: "Already decided (" + p.status + ")." };
    var ev = calendarEventFromArgs(args);
    if (!ev.ok) return { ok: false, error: ev.error };
    var old = p.payload || {};
    var payload = calendarProposalPayload(ev, { uid: old.calendarUid || "", name: old.calendarName || "" });
    if (!db.updateProposalPayload(id, payload)) return { ok: false, error: "Could not save the change." };
    return { ok: true, error: "" };
}
