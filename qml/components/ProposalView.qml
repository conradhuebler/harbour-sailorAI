// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// One row of the proposals table as a ProposalCard: the texts per kind and status, and the
// buttons, which go to the app (harbour-sailorAI.qml acceptProposal / editProposal /
// dismissProposal), never to the page: the state lives in the database, so a card works the same
// in a reopened chat and on the "To review" page. Used under bot messages in ChatPage and on
// ReviewPage. Today only kind 'event' (calendar). Claude Generated.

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

    function _date(iso) {
        var m = /^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?/.exec(String(iso || ""))
        if (!m) return null
        return new Date(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10),
                        m[4] ? parseInt(m[4], 10) : 0, m[5] ? parseInt(m[5], 10) : 0)
    }

    // "Mon 22.12.2026, 09:00–10:00" / "Mon 22.12.2026, all day" / across days with both dates
    function whenText() {
        var s = _date(pl.start)
        var e = _date(pl.end)
        if (!s) return String(pl.start || "")
        var day = Qt.formatDate(s, "ddd dd.MM.yyyy")
        if (pl.allDay) {
            if (e && Qt.formatDate(e, "yyyyMMdd") !== Qt.formatDate(s, "yyyyMMdd"))
                return qsTr("%1 – %2, all day").arg(day).arg(Qt.formatDate(e, "ddd dd.MM.yyyy"))
            return qsTr("%1, all day").arg(day)
        }
        if (e && Qt.formatDate(e, "yyyyMMdd") !== Qt.formatDate(s, "yyyyMMdd"))
            return day + ", " + Qt.formatTime(s, "hh:mm") + " – " + Qt.formatDate(e, "ddd dd.MM.yyyy") + ", " + Qt.formatTime(e, "hh:mm")
        return day + ", " + Qt.formatTime(s, "hh:mm") + (e ? "–" + Qt.formatTime(e, "hh:mm") : "")
    }

    heading: qsTr("Event proposal")
    title: String(pl.title || "")
    lines: {
        var out = [whenText()]
        if (pl.location) out.push(qsTr("Location: %1").arg(pl.location))
        if (pl.calendarName) out.push(qsTr("Calendar: %1").arg(pl.calendarName))
        if (open && LLMApi.proposalEventInPast(pl, new Date())) out.push(qsTr("This event is in the past."))
        return out
    }
    stateIsDone: !open
    stateIsError: status === "failed"
    stateText: {
        if (!proposal) return ""
        if (status === "pending") return qsTr("Not in the calendar yet. You decide.")
        if (status === "failed") return qsTr("Not added: %1").arg(proposal.result || qsTr("unknown reason"))
        if (status === "dismissed") return qsTr("Dismissed")
        if (status === "accepted") return proposal.result ? qsTr("Added to “%1”").arg(proposal.result) : qsTr("Adding…")
        return status
    }
    actions: !open ? [] : [
        { key: "add", text: status === "failed" ? qsTr("Try again") : qsTr("Add to calendar") },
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
