// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Proposal cards (docs/ASSISTANT.md "Action levels and proposal cards"): what the assistant
// proposes instead of doing it: calendar events (kinds 'event' = a new event,
// 'event_update' = change an existing event, 'event_delete' = delete one) and, since Dec 22, 2026,
// notes for the assistant's memory (kind 'note', payload { text }; MemoryTools.js has the rules) and
// changes of existing notes ('note_update', 'note_remove', 'note_merge'; MemoryTools.js
// memoryChangeProposal has the payloads) and, since Dec 23, 2026, mail drafts ('mail_draft';
// MailTools.js mailDraftPayload; saved into the account's Drafts folder, never sent). The row lives in the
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
        } else if (p.kind === "note") {
            // note proposals: own section, after the events. Claude Generated
            out.push({ kind: "proposal-note", id: p.id, title: String(pl.text || ""), detail: "", due: "", item: p });
        } else if (p.kind === "note_update" || p.kind === "note_remove" || p.kind === "note_merge") {
            // changes of existing notes: own section after the new notes. Claude Generated (Dec 22, 2026)
            out.push({ kind: "proposal-note-change", id: p.id, title: proposalNoteChangeTitle(p), detail: "", due: "", item: p });
        } else if (p.kind === "mail_draft") {
            // mail drafts: own section after the note changes. Claude Generated (Dec 23, 2026)
            out.push({ kind: "proposal-mail", id: p.id, title: String(pl.subject || ""),
                       detail: (pl.to || []).join(", "), due: "", item: p });
        } else if (p.kind === "event_update" || p.kind === "event_delete") {
            // same section and card as new events (ProposalView shows the kind). Claude Generated
            var ev = (p.kind === "event_update" ? pl.before : pl.snapshot) || {};
            out.push({ kind: "proposal-event", id: p.id, title: String(ev.title || ""),
                       detail: String(pl.calendarName || ""), due: String(ev.start || "").replace("T", " "), item: p });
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
        reason = _proposalCardReason(reason);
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

// Claude Generated: a tool reason without the sentences addressed to the model
function _proposalCardReason(reason) {
    return String(reason).replace(/\s*Tell the user so; do not create the event anywhere else\./, "")
                         .replace(/;?\s*the assistant changes and deletes events only in that calendar\. Tell the user so\./, ".")
                         .replace(/\s*Tell the user so\./, "");
}

// Claude Generated: every card's main button (app.acceptProposal) by kind. mem: see acceptNoteProposal;
// mailer: see acceptMailDraftProposal
function acceptProposalAny(db, cal, id, callback, mem, mailer) {
    var p = db.getProposal(id);
    if (p && p.kind === "note") acceptNoteProposal(db, mem, id, callback);
    else if (p && p.kind === "mail_draft") acceptMailDraftProposal(db, mailer, id, callback);   // Claude Generated (Dec 23, 2026)
    else if (p && (p.kind === "note_update" || p.kind === "note_remove" || p.kind === "note_merge")) acceptNoteChangeProposal(db, mem, id, callback);
    else if (p && (p.kind === "event_update" || p.kind === "event_delete")) acceptEventChangeProposal(db, cal, id, callback);
    else acceptEventProposal(db, cal, id, callback);
}

// Claude Generated: "Save" on a note card. Re-checks NOW with the notes as they are at the tap
// (MemoryTools.js memoryAddNote: empty, too long, already a note, 200 notes, storage cap; a
// refusal leaves status 'failed' with the code as result, the card says why and offers Retry), then
// claims the row (pending/failed -> accepted, conditional, so a double tap or the other page does
// nothing), then stores the notes once through mem.save. result: "saved" when accepted, the
// memoryAddProblem code ("count", "total", "duplicate", "long", "empty") or "store" when failed.
// mem: { items() -> notes now, save(items) -> bool }; today: "YYYY-MM-DD". callback(ok, text, status)
function acceptNoteProposal(db, mem, id, callback, today) {
    var p = db.getProposal(id);
    if (!p) { callback(false, "Proposal not found.", ""); return; }
    if (p.kind !== "note") { callback(false, "Unknown proposal kind: " + p.kind, p.status); return; }
    if (!proposalIsOpen(p)) { callback(false, "Already decided (" + p.status + ").", p.status); return; }
    if (!mem || typeof mem.items !== 'function' || typeof mem.save !== 'function') {
        db.setProposalStatus(id, "failed", "store", PROPOSAL_OPEN_STATES);
        callback(false, "The notes are not available.", "failed");
        return;
    }
    var day = today || _proposalToday();
    var add = memoryAddNote(mem.items(), (p.payload || {}).text, day);
    if (!add.ok) {
        db.setProposalStatus(id, "failed", add.code, PROPOSAL_OPEN_STATES);
        callback(false, memoryProblemText(add.code), "failed");
        return;
    }
    // The claim: only one caller goes on
    if (!db.setProposalStatus(id, "accepted", "", PROPOSAL_OPEN_STATES)) {
        callback(false, "Already being saved or decided.", "accepted");
        return;
    }
    var ok = false;
    try { ok = mem.save(add.items) !== false; } catch (e) { ok = false; }
    if (ok) {
        db.setProposalStatus(id, "accepted", "saved", ["accepted"]);
        callback(true, "Note saved (" + add.text.length + " characters).", "accepted");
    } else {
        db.setProposalStatus(id, "failed", "store", ["accepted"]);
        callback(false, "The note could not be stored.", "failed");
    }
}

// Claude Generated: "Edit" on a note card: the new text (MemoryEditDialog). Only an open note
// proposal; empty or too long is refused (the rest is checked when it is saved); it becomes
// 'pending' again. Returns { ok, error, code }.
function updateNoteProposal(db, id, text) {
    var p = db.getProposal(id);
    if (!p || p.kind !== "note") return { ok: false, error: "Proposal not found.", code: "" };
    if (!proposalIsOpen(p)) return { ok: false, error: "Already decided (" + p.status + ").", code: "" };
    var t = memoryNormalize(text);
    var code = !t ? "empty" : t.length > MEMORY_MAX_NOTE ? "long" : "";
    if (code) return { ok: false, error: memoryProblemText(code), code: code };
    var pl = JSON.parse(JSON.stringify(p.payload || {}));
    pl.text = t;
    if (!db.updateProposalPayload(id, pl)) return { ok: false, error: "Could not save the change.", code: "" };
    return { ok: true, error: "", code: "" };
}

function _proposalToday() {
    var d = new Date();
    var pad = function(n) { return n < 10 ? "0" + n : String(n); };
    return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate());
}

// Claude Generated: the user taps "Move"/"Apply" (event_update) or "Delete" (event_delete).
// Re-checks now: calendar access and "Allow changing and deleting events" on, the calendar chosen
// NOW is the one of the proposal, exists and is writable. Claims the row once (as acceptEventProposal),
// then looks the event up again: gone, moved to another day, read-only, recurring or changed since
// the proposal (title, time, all day, location differ from the stored snapshot) -> 'failed' with the
// reason, nothing written. Otherwise one cal.update / cal.remove. proposals.result: the calendar name
// when accepted ("unconfirmed:" + name when the device did not confirm it), the reason when failed.
// cal: as CalendarTools.js plus list(), update(), remove(). callback(ok, text, status)
function acceptEventChangeProposal(db, cal, id, callback) {
    var p = db.getProposal(id);
    if (!p) { callback(false, "Proposal not found.", ""); return; }
    var isDel = p.kind === "event_delete";
    if (!isDel && p.kind !== "event_update") { callback(false, "Unknown proposal kind: " + p.kind, p.status); return; }
    if (!proposalIsOpen(p)) { callback(false, "Already decided (" + p.status + ").", p.status); return; }
    var fail = function(reason, from) {
        reason = _proposalCardReason(reason);
        db.setProposalStatus(id, "failed", reason, from || PROPOSAL_OPEN_STATES);
        callback(false, reason, "failed");
    };
    var pl = p.payload || {};
    var target = calendarModifyTarget(cal);
    if (!target.ok) { fail(target.reason); return; }
    var nb = target.notebook;
    if (String(pl.calendarUid || "") !== String(nb.uid)) {
        fail("The event is in the calendar \"" + (pl.calendarName || "?") + "\", which is no longer the calendar chosen in Settings → Assistant.");
        return;
    }
    var ref = calendarParseRef(pl.ref);
    var expected = isDel ? pl.snapshot : pl.before;
    if (!ref || String(ref.instanceId) !== String(pl.instanceId || "") || !expected) { fail("The proposal is incomplete."); return; }
    var dc = null;
    if (!isDel) {
        dc = calendarDeviceChange(pl.after || {}, pl.notesChanged === true);
        if (!dc.ok) { fail(dc.error); return; }
    }
    if (typeof cal.list !== 'function' || typeof (isDel ? cal.remove : cal.update) !== 'function') { fail("The calendar is not available."); return; }
    // The claim: only one caller goes on (result "" while it runs: the card shows "Changing…"/"Deleting…")
    if (!db.setProposalStatus(id, "accepted", "", PROPOSAL_OPEN_STATES)) {
        callback(false, "Already being handled or decided.", "accepted");
        return;
    }
    var answered = false;
    var done = function(ok, message, confirmed) {
        if (answered) return;   // a device call that answers twice changes nothing
        answered = true;
        if (ok) {
            db.setProposalStatus(id, "accepted", (confirmed === false ? "unconfirmed:" : "") + String(nb.name || ""), ["accepted"]);
            callback(true, (isDel ? "Deleted from \"" : "Changed in \"") + nb.name + "\"" + (confirmed === false ? " (not confirmed)." : "."), "accepted");
        } else {
            fail(message || "The calendar did not save the change.", ["accepted"]);
        }
    };
    calendarFindEvent(cal, ref, function(e, err) {
        if (err) { fail(err, ["accepted"]); return; }
        if (!e) { fail("The event no longer exists on " + ref.startText.substring(0, 10) + " (deleted or moved since the proposal).", ["accepted"]); return; }
        var problem = calendarEventEditProblem(e, nb);
        if (problem) { fail(problem, ["accepted"]); return; }
        var now = calendarEventSnapshot(e);
        if (!calendarSnapshotsEqual(now, expected)) {
            fail("The event was changed since the proposal (now: \"" + now.title + "\", " + calendarWhenText(now)
                 + "). Dismiss this card and ask the assistant again.", ["accepted"]);
            return;
        }
        var deviceRef = { instanceId: String(e.instanceId), day: ref.day, notebookUid: String(nb.uid) };
        try {
            if (isDel) cal.remove(deviceRef, done);
            else cal.update(deviceRef, dc.change, done);
        } catch (ex) {
            done(false, "The calendar call failed: " + ex);
        }
    });
}

// Claude Generated: "Change" on an event_update card: the new values from the dialog (args =
// calendar_create argument format). The event and the "before" snapshot stay; the change must still
// change something. Only an open proposal; it becomes 'pending' again. Returns { ok, error }.
function updateEventChangeProposal(db, id, args) {
    var p = db.getProposal(id);
    if (!p || p.kind !== "event_update") return { ok: false, error: "Proposal not found." };
    if (!proposalIsOpen(p)) return { ok: false, error: "Already decided (" + p.status + ")." };
    var ev = calendarEventFromArgs(args);
    if (!ev.ok) return { ok: false, error: ev.error.replace("calendar_create needs", "The change needs") };
    var pl = JSON.parse(JSON.stringify(p.payload || {}));
    var notes = pl.after ? pl.after.notes : undefined;
    pl.after = { title: ev.title, start: calendarIsoText(ev.start, ev.allDay), end: calendarIsoText(ev.end, ev.allDay),
                 allDay: ev.allDay === true, location: ev.location || "" };
    if (pl.notesChanged === true) pl.after.notes = notes || "";
    if (!calendarChangeLines(pl.before || {}, pl.after, pl.notesChanged === true).length)
        return { ok: false, error: "The event already has these values." };
    if (!db.updateProposalPayload(id, pl)) return { ok: false, error: "Could not save the change." };
    return { ok: true, error: "" };
}

// ------------------------------------------------------------------------------------------
// Changes of existing notes (Dec 22, 2026, decision "note audit as an option"). Claude Generated

// Claude Generated: the line a change proposal is listed with: the new text (update, merge) or the
// text that goes (remove)
function proposalNoteChangeTitle(p) {
    var pl = (p && p.payload) || {};
    if (p.kind === "note_update") return String(pl.after || "");
    if (p.kind === "note_merge") return String(pl.text || "");
    return String(pl.text || "");
}

// Claude Generated: "Apply" (note_update), "Remove" (note_remove) or "Merge" (note_merge) on a card.
// Re-checks NOW against the notes as they are at the tap: every note of the proposal still exists
// and still has the text it had when it was proposed (else failed "missing" / "changed": the
// proposal is stale, the card says so and the user dismisses it), then the new text with the
// rules of the notes page (empty, too long, the same text, a duplicate of another note, the storage
// cap). Then the row is claimed (pending/failed -> accepted, conditional: a double tap or the same
// card on the dashboard does nothing) and the notes are stored ONCE through mem.save (a merge
// writes the merged note and removes the others in that one write). result: "applied", "removed"
// or "merged" when accepted; the code ("missing", "changed", "empty", "long", "same", "duplicate",
// "total", "ids", "store") when failed. mem: { items(), save(items) -> bool }. callback(ok, text, status)
function acceptNoteChangeProposal(db, mem, id, callback, nowMs) {
    var p = db.getProposal(id);
    if (!p) { callback(false, "Proposal not found.", ""); return; }
    var kind = p.kind;
    if (kind !== "note_update" && kind !== "note_remove" && kind !== "note_merge") {
        callback(false, "Unknown proposal kind: " + kind, p.status);
        return;
    }
    if (!proposalIsOpen(p)) { callback(false, "Already decided (" + p.status + ").", p.status); return; }
    var fail = function(code, from) {
        db.setProposalStatus(id, "failed", code, from || PROPOSAL_OPEN_STATES);
        callback(false, memoryProblemText(code), "failed");
    };
    if (!mem || typeof mem.items !== 'function' || typeof mem.save !== 'function') { fail("store"); return; }
    var pl = p.payload || {};
    var items = mem.items();
    var next = null;
    var done = "";
    if (kind === "note_merge") {
        var ids = memoryMergeIds(pl.noteIds);
        if (!ids) { fail("ids"); return; }
        var stale = memorySnapshotProblem(items, ids, pl.texts);
        if (stale) { fail(stale); return; }
        var m = memoryMergeNotes(items, ids, pl.text, nowMs);
        if (!m.ok) { fail(m.code); return; }
        next = m.items;
        done = "merged";
    } else {
        var noteId = String(pl.noteId === undefined || pl.noteId === null ? "" : pl.noteId);
        var stale1 = memorySnapshotProblem(items, [noteId], [kind === "note_update" ? pl.before : pl.text]);
        if (stale1) { fail(stale1); return; }
        if (kind === "note_remove") {
            next = memoryRemoveNote(items, noteId);
            done = "removed";
        } else {
            var pinned = typeof pl.pinned === 'boolean' ? pl.pinned : undefined;
            var current = memoryFindNote(items, noteId);
            var code = memoryUpdateProblem(items, noteId, pl.after);
            // the same text with only the pin changed (Edit on the card) is a change
            if (code === "same" && pinned !== undefined && pinned !== (current.pinned === true)) code = "";
            if (code) { fail(code); return; }
            var u = memoryUpdateNote(items, noteId, pl.after, pinned, nowMs);
            if (!u.ok) { fail(u.code); return; }
            next = u.items;
            done = "applied";
        }
    }
    // The claim: only one caller goes on
    if (!db.setProposalStatus(id, "accepted", "", PROPOSAL_OPEN_STATES)) {
        callback(false, "Already being handled or decided.", "accepted");
        return;
    }
    var ok = false;
    try { ok = mem.save(next) !== false; } catch (e) { ok = false; }
    if (ok) {
        db.setProposalStatus(id, "accepted", done, ["accepted"]);
        callback(true, done === "merged" ? "Notes merged." : done === "removed" ? "Note removed." : "Note changed.", "accepted");
    } else {
        fail("store", ["accepted"]);
    }
}

// Claude Generated: "Edit" on a "Change note" card (text and, optionally, the pin) or a "Merge
// notes" card (the merged text). Only an open proposal; empty or too long refused; it becomes
// 'pending' again (the rest is checked when it is applied). pinned: true/false sets the flag the
// note should get (a value equal to the note's flag at proposal time removes the change),
// undefined keeps the proposal's. Returns { ok, error, code }.
function updateNoteChangeProposal(db, id, text, pinned) {
    var p = db.getProposal(id);
    if (!p || (p.kind !== "note_update" && p.kind !== "note_merge")) return { ok: false, error: "Proposal not found.", code: "" };
    if (!proposalIsOpen(p)) return { ok: false, error: "Already decided (" + p.status + ").", code: "" };
    var t = memoryNormalize(text);
    var code = !t ? "empty" : t.length > MEMORY_MAX_NOTE ? "long" : "";
    if (code) return { ok: false, error: memoryProblemText(code), code: code };
    var pl = JSON.parse(JSON.stringify(p.payload || {}));
    if (p.kind === "note_update") {
        pl.after = t;
        if (typeof pinned === 'boolean') {
            if (pinned === (pl.pinnedBefore === true)) delete pl.pinned;
            else pl.pinned = pinned;
        }
        if (t === memoryNormalize(pl.before) && typeof pl.pinned !== 'boolean') return { ok: false, error: memoryProblemText("same"), code: "same" };
    } else {
        pl.text = t;
    }
    if (!db.updateProposalPayload(id, pl)) return { ok: false, error: "Could not save the change.", code: "" };
    return { ok: true, error: "", code: "" };
}

// ------------------------------------------------------------------------------------------
// Mail drafts (Dec 23, 2026, maintainer decision "make mail drafts"). Claude Generated

// Claude Generated: "Save draft" on a mail draft card. Re-checks NOW: mail access on, the
// addresses, subject and text (MailTools.js mailDraftCheck), the account still exists (its address
// is taken now). Then claims the row once (pending/failed -> accepted, conditional: a double tap or
// the same card on the dashboard does nothing) and calls mailer.saveDraft ONCE. Nothing is sent.
// proposals.result: the account name when accepted ("" while the draft is written: "Saving…"),
// the reason (English) when failed; Retry is possible.
// mailer: { enabled, accounts() -> [{ id, name, address }], saveDraft(draft, cb(ok, message)) }
// with draft = { accountId, from, to[], cc[], subject, body, originalMessageId (0 = new mail) }.
// callback(ok, text, status)
function acceptMailDraftProposal(db, mailer, id, callback) {
    var p = db.getProposal(id);
    if (!p) { callback(false, "Proposal not found.", ""); return; }
    if (p.kind !== "mail_draft") { callback(false, "Unknown proposal kind: " + p.kind, p.status); return; }
    if (!proposalIsOpen(p)) { callback(false, "Already decided (" + p.status + ").", p.status); return; }
    var fail = function(reason, from) {
        db.setProposalStatus(id, "failed", reason, from || PROPOSAL_OPEN_STATES);
        callback(false, reason, "failed");
    };
    var pl = p.payload || {};
    if (!mailer || mailer.enabled !== true) { fail("Mail access is switched off in Settings → Assistant."); return; }
    var c = mailDraftCheck(pl);
    if (!c.ok) { fail(c.error); return; }
    var accounts;
    try { accounts = typeof mailer.accounts === 'function' ? mailer.accounts() : []; } catch (e) { accounts = []; }
    var account = mailDraftFindAccount(accounts, pl.accountId);
    if (!account) { fail("The mail account \"" + (pl.accountName || pl.accountId) + "\" no longer exists on this phone."); return; }
    if (!mailDraftAddress(account.address)) { fail("The mail account \"" + (account.name || account.id) + "\" has no sender address."); return; }
    if (typeof mailer.saveDraft !== 'function') { fail("Mail is not available."); return; }
    // The claim: only one caller goes on
    if (!db.setProposalStatus(id, "accepted", "", PROPOSAL_OPEN_STATES)) {
        callback(false, "Already being saved or decided.", "accepted");
        return;
    }
    var name = String(account.name || account.address || "mail account");
    var answered = false;
    var done = function(ok, message) {
        if (answered) return;   // a writer that answers twice changes nothing
        answered = true;
        if (ok) {
            db.setProposalStatus(id, "accepted", name, ["accepted"]);
            callback(true, "Draft saved in \"" + name + "\".", "accepted");
        } else {
            fail(message || "The mail store did not save the draft.", ["accepted"]);
        }
    };
    try {
        mailer.saveDraft({ accountId: parseInt(account.id, 10), from: String(account.address), to: c.draft.to, cc: c.draft.cc,
                           subject: c.draft.subject, body: c.draft.body,
                           originalMessageId: pl.inReplyTo && pl.inReplyTo.mailId > 0 ? parseInt(pl.inReplyTo.mailId, 10) : 0 }, done);
    } catch (ex) {
        done(false, "The mail store call failed: " + ex);
    }
}

// Claude Generated: "Edit" on a mail draft card (MailDraftEditDialog: To, Cc, subject, text). The
// account, the reply link and the reason stay. Only an open proposal; checked with mailDraftCheck;
// it becomes 'pending' again. Returns { ok, error }.
function updateMailDraftProposal(db, id, fields) {
    var p = db.getProposal(id);
    if (!p || p.kind !== "mail_draft") return { ok: false, error: "Proposal not found." };
    if (!proposalIsOpen(p)) return { ok: false, error: "Already decided (" + p.status + ")." };
    var c = mailDraftCheck(fields);
    if (!c.ok) return { ok: false, error: c.error };
    var pl = JSON.parse(JSON.stringify(p.payload || {}));
    pl.to = c.draft.to;
    pl.cc = c.draft.cc;
    pl.subject = c.draft.subject;
    pl.body = c.draft.body;
    if (!db.updateProposalPayload(id, pl)) return { ok: false, error: "Could not save the change." };
    return { ok: true, error: "" };
}

// Claude Generated: the mailto: link of a draft for "Open in Mail" (the system composer; nothing
// is sent by the app). Cc, subject and body as query fields, percent-encoded (RFC 6068).
function mailDraftMailto(pl) {
    pl = pl || {};
    var enc = function(s) { return encodeURIComponent(String(s || "")); };
    var q = [];
    // the addresses passed mailDraftCheck (no spaces, commas or "?&"): kept as they are, since not
    // every handler decodes "%40"
    if ((pl.cc || []).length) q.push("cc=" + (pl.cc || []).join(","));
    if (pl.subject) q.push("subject=" + enc(pl.subject));
    if (pl.body) q.push("body=" + enc(String(pl.body).replace(/\r?\n/g, "\r\n")));
    return "mailto:" + (pl.to || []).join(",") + (q.length ? "?" + q.join("&") : "");
}

// Claude Generated: the draft as plain text for "Copy"
function mailDraftPlainText(pl) {
    pl = pl || {};
    var lines = ["To: " + (pl.to || []).join(", ")];
    if ((pl.cc || []).length) lines.push("Cc: " + pl.cc.join(", "));
    lines.push("Subject: " + String(pl.subject || ""));
    return lines.join("\n") + "\n\n" + String(pl.body || "");
}
