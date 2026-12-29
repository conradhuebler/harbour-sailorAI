// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// One row of the proposals table as a ProposalCard: the texts per kind and status, and the
// buttons, which go to the app (harbour-sailorAI.qml acceptProposal / editProposal /
// dismissProposal), never to the page: the state lives in the database, so a card works the same
// in a reopened chat and on the "To review" page. Used under bot messages in ChatPage and on
// ReviewPage. Kinds: 'event' (new calendar event), 'event_update' (move/change an existing event:
// payload.before / payload.after), 'event_delete' (payload.snapshot), 'note' (a note for the
// assistant's memory, payload.text; Save / Edit / Dismiss) and, since Dec 22, 2026, changes of
// existing notes: 'note_update' ("Change note": before → after; Apply / Edit / Dismiss),
// 'note_remove' ("Remove note"; Remove / Dismiss), 'note_merge' ("Merge notes"; Merge / Edit /
// Dismiss), from memory_update / memory_remove or the note audit; since Dec 23, 2026 'mail_draft'
// ("Mail draft": To/Cc/subject, the body collapsed; Save draft / Edit / Dismiss; saved into the
// Drafts folder of the account, never sent). Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/LLMApi.js" as LLMApi

ProposalCard {
    id: view

    // a row of SimpleDatabase.getProposal / loadConversationProposals
    property var proposal: null
    readonly property var pl: proposal && proposal.payload ? proposal.payload : ({})
    readonly property string status: proposal ? proposal.status : ""
    readonly property bool open: status === "pending" || status === "failed"
    readonly property string kind: proposal ? proposal.kind : ""
    readonly property bool isUpdate: kind === "event_update"
    readonly property bool isDelete: kind === "event_delete"
    readonly property bool isNote: kind === "note"
    // Claude Generated (Dec 22, 2026): changes of existing notes
    readonly property bool isNoteUpdate: kind === "note_update"
    readonly property bool isNoteRemove: kind === "note_remove"
    readonly property bool isNoteMerge: kind === "note_merge"
    readonly property bool isNoteChange: isNoteUpdate || isNoteRemove || isNoteMerge
    readonly property bool isMail: kind === "mail_draft"   // Claude Generated (Dec 23, 2026)
    // the event shown: the new values of a new event, the old ones of a change or deletion
    readonly property var ev: isUpdate ? (pl.before || {}) : isDelete ? (pl.snapshot || {}) : pl
    readonly property var after: isUpdate ? (pl.after || {}) : ({})
    readonly property bool timeChanged: isUpdate && (String(ev.start) !== String(after.start)
                                                     || String(ev.end) !== String(after.end) || ev.allDay !== after.allDay)
    // accepted result: the calendar name, "unconfirmed:" + name when the phone did not confirm it
    readonly property bool unconfirmed: String(proposal ? proposal.result : "").indexOf("unconfirmed:") === 0
    readonly property string resultName: unconfirmed ? String(proposal.result).substring(12) : String(proposal ? proposal.result : "")

    function _date(iso) {
        var m = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/.exec(String(iso || ""))
        if (!m) return null
        return new Date(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10),
                        m[4] ? parseInt(m[4], 10) : 0, m[5] ? parseInt(m[5], 10) : 0)
    }

    // "Mon 22.12.2026, 09:00–10:00" / "Mon 22.12.2026, all day" / across days with both dates
    // x: { start, end, allDay } (default: the payload of a new event)
    function whenText(x) {
        x = x || pl
        var s = _date(x.start)
        var e = _date(x.end)
        if (!s) return String(x.start || "")
        var day = Qt.formatDate(s, "ddd dd.MM.yyyy")
        if (x.allDay) {
            if (e && Qt.formatDate(e, "yyyyMMdd") !== Qt.formatDate(s, "yyyyMMdd"))
                return qsTr("%1 – %2, all day").arg(day).arg(Qt.formatDate(e, "ddd dd.MM.yyyy"))
            return qsTr("%1, all day").arg(day)
        }
        if (e && Qt.formatDate(e, "yyyyMMdd") !== Qt.formatDate(s, "yyyyMMdd"))
            return day + ", " + Qt.formatTime(s, "hh:mm") + " – " + Qt.formatDate(e, "ddd dd.MM.yyyy") + ", " + Qt.formatTime(e, "hh:mm")
        return day + ", " + Qt.formatTime(s, "hh:mm") + (e ? "–" + Qt.formatTime(e, "hh:mm") : "")
    }

    // Claude Generated: the reason of a note card that could not be saved (proposals.result = a
    // MemoryTools.js memoryAddProblem code, or "store")
    function noteFailText(code) {
        if (code === "count") return qsTr("Not saved: the notes are full (%1). Delete one in Settings → Assistant → Notes.").arg(LLMApi.MEMORY_MAX_ITEMS)
        if (code === "total") return qsTr("Not saved: the notes have reached the storage limit (%1 characters in all). Shorten or delete notes first.").arg(LLMApi.MEMORY_MAX_TOTAL)
        if (code === "long") return qsTr("Not saved: a note can have at most %1 characters.").arg(LLMApi.MEMORY_MAX_NOTE)
        if (code === "empty") return qsTr("Not saved: the note is empty.")
        if (code === "duplicate") return qsTr("Not saved: this note is already saved.")
        if (code === "store") return qsTr("Not saved: the notes could not be stored.")
        return qsTr("Not saved: %1").arg(code || qsTr("unknown reason"))
    }

    // Claude Generated: the reason of a change card that could not be applied (proposals.result =
    // a code of Proposals.js acceptNoteChangeProposal)
    function noteChangeFailText(code) {
        var what = isNoteRemove ? qsTr("Not removed: %1") : isNoteMerge ? qsTr("Not merged: %1") : qsTr("Not changed: %1")
        var why
        if (code === "missing") why = qsTr("the note no longer exists. Dismiss this card.")
        else if (code === "changed") why = qsTr("the note was changed since the proposal. Dismiss this card.")
        else if (code === "same") why = qsTr("the note already has this text.")
        else if (code === "duplicate") why = qsTr("another note already has this text.")
        else if (code === "long") why = qsTr("a note can have at most %1 characters.").arg(LLMApi.MEMORY_MAX_NOTE)
        else if (code === "empty") why = qsTr("the new text is empty.")
        else if (code === "total") why = qsTr("the notes have reached the storage limit (%1 characters in all).").arg(LLMApi.MEMORY_MAX_TOTAL)
        else if (code === "ids") why = qsTr("the proposal is incomplete.")
        else if (code === "store") why = qsTr("the notes could not be stored.")
        else why = code || qsTr("unknown reason")
        return what.arg(why)
    }

    heading: isMail ? (pl.inReplyTo ? qsTr("Mail draft (reply)") : qsTr("Mail draft"))
             : isNoteUpdate ? qsTr("Change note") : isNoteRemove ? qsTr("Remove note") : isNoteMerge ? qsTr("Merge notes")
             : isNote ? qsTr("Note proposal") : isUpdate ? qsTr("Proposal: change an event") : isDelete ? qsTr("Proposal: delete an event") : qsTr("Event proposal")
    title: isMail ? String(pl.subject || "") : isNoteUpdate ? String(pl.after || "") : (isNote || isNoteRemove || isNoteMerge) ? String(pl.text || "") : isUpdate ? (timeChanged ? qsTr("Move: %1") : qsTr("Change: %1")).arg(String(ev.title || ""))
         : isDelete ? qsTr("Delete: %1 (%2)").arg(String(ev.title || "")).arg(whenText(ev))
         : String(pl.title || "")
    bodyText: isMail ? String(pl.body || "") : ""
    lines: {
        var out = []
        if (isMail) {
            // Claude Generated (Dec 23, 2026)
            out.push(qsTr("To: %1", "mail recipients").arg((pl.to || []).join(", ")))
            if ((pl.cc || []).length) out.push(qsTr("Cc: %1").arg(pl.cc.join(", ")))
            out.push(qsTr("Account: %1").arg(String(pl.accountName || "") + (pl.from && pl.from !== pl.accountName ? " <" + pl.from + ">" : "")))
            if (pl.original) out.push(qsTr("Reply to: %1").arg(String(pl.original)))
            if (pl.reason) out.push(qsTr("Why: %1").arg(String(pl.reason)))
            return out
        }
        if (isNote) {
            // Claude Generated
            if (open) out.push(qsTr("The assistant would keep this note and use it in future conversations where it fits."))
            return out
        }
        if (isNoteChange) {
            // Claude Generated (Dec 22, 2026): before → after, the notes of a merge, the reason
            if (isNoteUpdate) {
                out.push(qsTr("Instead of: %1").arg(String(pl.before || "")))
                if (typeof pl.pinned === "boolean")
                    out.push(pl.pinned ? qsTr("The note becomes pinned.") : qsTr("The note is no longer pinned."))
                else if (pl.pinnedBefore) out.push(qsTr("Pinned note"))
            } else if (isNoteRemove) {
                if (pl.pinned) out.push(qsTr("Pinned note"))
                if (open) out.push(qsTr("The note is deleted when you tap Remove."))
            } else {
                var texts = pl.texts || []
                out.push(qsTr("Replaces %n note(s):", "", texts.length))
                for (var i = 0; i < texts.length; i++) out.push("• " + String(texts[i]))
                if (pl.pinned) out.push(qsTr("The merged note stays pinned."))
            }
            if (pl.reason) out.push(qsTr("Why: %1").arg(String(pl.reason)))
            if (pl.source === "audit") out.push(qsTr("Suggested by the note audit."))
            return out
        }
        if (isUpdate) {
            // Claude Generated: before → after, only what changes
            if (timeChanged) {
                out.push(qsTr("From: %1").arg(whenText(ev)))
                out.push(qsTr("To: %1").arg(whenText(after)))
            } else {
                out.push(whenText(ev))
            }
            if (String(after.title || "") !== String(ev.title || "")) out.push(qsTr("New title: %1").arg(after.title))
            if (String(after.location || "") !== String(ev.location || ""))
                out.push(qsTr("Location: %1 → %2").arg(ev.location || qsTr("none")).arg(after.location || qsTr("none")))
            if (pl.notesChanged) out.push(qsTr("The notes are replaced."))
        } else if (isDelete) {
            if (ev.location) out.push(qsTr("Location: %1").arg(ev.location))
            out.push(qsTr("Deleting cannot be undone."))
        } else {
            out.push(whenText())
            if (pl.location) out.push(qsTr("Location: %1").arg(pl.location))
        }
        if (pl.calendarName) out.push(qsTr("Calendar: %1").arg(pl.calendarName))
        if (!isUpdate && !isDelete && open && LLMApi.proposalEventInPast(pl, new Date())) out.push(qsTr("This event is in the past."))
        return out
    }
    stateIsDone: !open
    stateIsError: status === "failed"
    stateText: {
        if (!proposal) return ""
        if (isMail) {
            // Claude Generated (Dec 23, 2026): the app never sends; "saved" means the Drafts folder
            if (status === "pending") return qsTr("Not saved yet, nothing is sent. You decide.")
            if (status === "failed") return qsTr("Not saved: %1").arg(proposal.result || qsTr("unknown reason"))
            if (status === "dismissed") return qsTr("Dismissed")
            if (status === "accepted") return proposal.result ? qsTr("Saved in Drafts of “%1”; send it from the Mail app.").arg(proposal.result) : qsTr("Saving…")
            return status
        }
        if (isNoteChange) {
            // Claude Generated (Dec 22, 2026)
            if (status === "pending") return isNoteRemove ? qsTr("Not removed yet. You decide.")
                                           : isNoteMerge ? qsTr("Not merged yet. You decide.") : qsTr("Not changed yet. You decide.")
            if (status === "failed") return noteChangeFailText(String(proposal.result || ""))
            if (status === "dismissed") return qsTr("Dismissed")
            if (status === "accepted") {
                if (!proposal.result) return qsTr("Saving…")
                return isNoteRemove ? qsTr("Removed") : isNoteMerge ? qsTr("Merged") : qsTr("Changed")
            }
            return status
        }
        if (isNote) {
            // Claude Generated
            if (status === "pending") return qsTr("Not saved yet. You decide.")
            if (status === "failed") return noteFailText(String(proposal.result || ""))
            if (status === "dismissed") return qsTr("Dismissed")
            if (status === "accepted") return proposal.result ? qsTr("Saved") : qsTr("Saving…")
            return status
        }
        if (isUpdate || isDelete) {
            // Claude Generated
            if (status === "pending") return isDelete ? qsTr("Not deleted yet. You decide.") : qsTr("Not changed yet. You decide.")
            if (status === "failed") return (isDelete ? qsTr("Not deleted: %1") : qsTr("Not changed: %1")).arg(proposal.result || qsTr("unknown reason"))
            if (status === "dismissed") return qsTr("Dismissed")
            if (status === "accepted") {
                if (!proposal.result) return isDelete ? qsTr("Deleting…") : qsTr("Changing…")
                if (unconfirmed) return qsTr("Sent to “%1”, but the calendar did not confirm it. Check it in the Calendar app.").arg(resultName)
                return (isDelete ? qsTr("Deleted from “%1”") : qsTr("Changed in “%1”")).arg(resultName)
            }
            return status
        }
        if (status === "pending") return qsTr("Not in the calendar yet. You decide.")
        if (status === "failed") return qsTr("Not added: %1").arg(proposal.result || qsTr("unknown reason"))
        if (status === "dismissed") return qsTr("Dismissed")
        if (status === "accepted") return proposal.result ? qsTr("Added to “%1”").arg(proposal.result) : qsTr("Adding…")
        return status
    }
    actions: !open ? []
        // Claude Generated (Dec 23, 2026): Open in Mail and Copy are in the Edit dialog
        : isMail ? [
            { key: "add", text: status === "failed" ? qsTr("Retry") : qsTr("Save draft") },
            { key: "change", text: qsTr("Edit") },
            { key: "dismiss", text: qsTr("Dismiss") }
        ]
        // Claude Generated (Dec 22, 2026)
        : isNoteUpdate ? [
            { key: "add", text: status === "failed" ? qsTr("Retry") : qsTr("Apply") },
            { key: "change", text: qsTr("Edit") },
            { key: "dismiss", text: qsTr("Dismiss") }
        ]
        : isNoteRemove ? [
            { key: "add", text: status === "failed" ? qsTr("Retry") : qsTr("Remove") },
            { key: "dismiss", text: qsTr("Dismiss") }
        ]
        : isNoteMerge ? [
            { key: "add", text: status === "failed" ? qsTr("Retry") : qsTr("Merge") },
            { key: "change", text: qsTr("Edit") },
            { key: "dismiss", text: qsTr("Dismiss") }
        ]
        : isNote ? [
            { key: "add", text: status === "failed" ? qsTr("Retry") : qsTr("Save") },
            { key: "change", text: qsTr("Edit") },
            { key: "dismiss", text: qsTr("Dismiss") }
        ]
        : isDelete ? [
            { key: "add", text: status === "failed" ? qsTr("Retry") : qsTr("Delete") },
            { key: "dismiss", text: qsTr("Dismiss") }
        ]
        : isUpdate ? [
            { key: "add", text: status === "failed" ? qsTr("Retry") : timeChanged ? qsTr("Move") : qsTr("Apply") },
            { key: "change", text: qsTr("Change") },
            { key: "dismiss", text: qsTr("Dismiss") }
        ]
        : [
            { key: "add", text: status === "failed" ? qsTr("Retry") : qsTr("Add") },
            { key: "change", text: qsTr("Change") },
            { key: "dismiss", text: qsTr("Dismiss") }
        ]

    onActionTriggered: {
        if (!proposal) return
        if (key === "add") app.acceptProposal(proposal.id)
        else if (key === "change") app.editProposal(proposal.id)
        else if (key === "dismiss") app.dismissProposal(proposal.id)
    }
}
