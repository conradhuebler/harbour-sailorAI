// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// CoverPage.qml: the active cover shown while the app is minimised. Claude Generated (cover
// rework, Dec 2026): app icon, a busy state while an answer is generated anywhere in the app,
// otherwise open to-dos, chats and today's next calendar event; actions New chat, Assistant,
// New to-do (Review while actions are required, Stop while an answer runs). Kept cheap: no
// timers of its own, no network; data is read only when the cover becomes active
// (status === Cover.Active) and when a generation ends while it is visible.
import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/DebugLogger.js" as DebugLogger

CoverBackground {
    id: coverBackground

    // Set by harbour-sailorAI.qml
    property int conversationCount: 0
    property bool hasActiveProviders: false
    property bool generating: false
    property int dueTaskCount: 0        // app.dueTaskIds.length

    // Claude Generated: "actions required" = the number of rows of ReviewPage, from the one
    // aggregation app.pendingActions() (suggested to-dos, "done" suggestions, due assistant tasks;
    // a later source such as calendar proposals is added there, not here). dueTaskCount only
    // triggers a re-read when the scheduler changes app.dueTaskIds while the cover is shown.
    property int actionsRequired: 0

    signal newChatRequested()
    signal assistantRequested()
    signal newTodoRequested()
    signal reviewRequested()
    // Keep generating: stop every running answer (also of chats the user has left). Claude Generated
    signal stopRequested()

    // Read on activation (refresh()). Claude Generated
    property int openTodoCount: 0
    property string nextEventText: ""

    // Cache of today's timed events for the next-event line: the calendar is asked at most
    // once per calendarCacheMs and day; the "next" event is picked from the cache each time.
    readonly property int calendarCacheMs: 5 * 60 * 1000
    property var _events: []
    property string _eventsDay: ""
    property double _eventsFetchedAt: 0
    property bool _calendarPending: false

    function isOn(v) { return v === true || v === "true" }

    ConfigurationValue { id: calendarConfig; key: "/SailorAI/assistant_calendar_enabled"; defaultValue: false }
    ConfigurationValue { id: todosConfig; key: "/SailorAI/assistant_todos_enabled"; defaultValue: true }

    readonly property bool calendarOn: isOn(calendarConfig.value)
    readonly property bool todosOn: isOn(todosConfig.value)

    // The calendar component (and its org.nemomobile.calendar plugin) is only created while
    // the calendar source is switched on in the assistant settings. Claude Generated
    Loader {
        id: calendarLoader
        active: coverBackground.calendarOn
        source: "../components/CalendarAccess.qml"
    }

    function refresh() {
        var today = Qt.formatDate(new Date(), "yyyy-MM-dd")
        var counts = todosOn ? app.database.todoCounts(today) : null
        openTodoCount = counts ? counts.open : 0
        actionsRequired = app.pendingActions().length
        refreshNextEvent(today)
        DebugLogger.logInfo("CoverPage", "Refreshed: " + openTodoCount + " open to-dos, " + actionsRequired
                            + " actions required, " + conversationCount
                            + " chats, calendar " + (calendarOn ? "on" : "off") + ", generating " + generating)
    }

    function refreshNextEvent(today) {
        if (!calendarOn) { nextEventText = ""; return }
        var fresh = _eventsDay === today && (Date.now() - _eventsFetchedAt) < calendarCacheMs
        if (fresh || _calendarPending || !calendarLoader.item) { pickNextEvent(); return }
        _calendarPending = true
        var midnight = new Date()
        midnight.setHours(0, 0, 0, 0)
        calendarLoader.item.list(midnight, midnight, function(events, err) {
            _calendarPending = false
            if (err) DebugLogger.logError("CoverPage", "Calendar query failed: " + err)
            var timed = (events || []).filter(function(e) { return !e.allDay })
            timed.sort(function(a, b) { return a.start - b.start })
            _events = timed
            _eventsDay = today
            _eventsFetchedAt = Date.now()
            DebugLogger.logInfo("CoverPage", "Calendar: " + _events.length + " timed events today")
            pickNextEvent()
        })
    }

    // The first timed event of today that has not ended yet (running or upcoming).
    function pickNextEvent() {
        var now = Date.now()
        nextEventText = ""
        for (var i = 0; i < _events.length; i++) {
            if (_events[i].end > now) {
                nextEventText = Qt.formatTime(new Date(_events[i].start), "hh:mm") + " " + _events[i].title
                return
            }
        }
    }

    onStatusChanged: if (status === Cover.Active) refresh()
    // An answer can add to-dos: read again when it ends while the cover is shown
    onGeneratingChanged: if (!generating && status === Cover.Active) refresh()
    onDueTaskCountChanged: if (status === Cover.Active) refresh()
    // A proposal or to-do suggestion arrived or was decided while the cover is shown (a
    // background run): only the count is read again, no calendar query. Claude Generated
    Connections {
        target: app.database
        onProposalDataChanged: if (coverBackground.status === Cover.Active) coverBackground.actionsRequired = app.pendingActions().length
        onTodoDataChanged: if (coverBackground.status === Cover.Active) {
            coverBackground.actionsRequired = app.pendingActions().length
            if (coverBackground.todosOn)
                coverBackground.openTodoCount = app.database.todoCounts(Qt.formatDate(new Date(), "yyyy-MM-dd")).open
        }
    }
    onTodosOnChanged: if (status === Cover.Active) refresh()
    onCalendarOnChanged: if (!calendarOn) { nextEventText = ""; _events = []; _eventsDay = "" }

    Image {
        id: appIcon
        anchors.horizontalCenter: parent.horizontalCenter
        y: Theme.paddingLarge
        width: parent.width * 0.4
        height: width
        fillMode: Image.PreserveAspectFit
        sourceSize.width: width
        sourceSize.height: height

        // Installed 172 px icon first, a theme icon as fallback
        property var iconPaths: [
            "/usr/share/icons/hicolor/172x172/apps/harbour-sailorAI.png",
            "image://theme/icon-l-chat"
        ]
        property int currentPathIndex: 0

        Component.onCompleted: source = iconPaths[0]

        onStatusChanged: {
            if (status === Image.Error && currentPathIndex < iconPaths.length - 1) {
                currentPathIndex++
                DebugLogger.logNormal("CoverPage", "Icon not found at " + iconPaths[currentPathIndex - 1]
                                      + ", trying " + iconPaths[currentPathIndex])
                source = iconPaths[currentPathIndex]
            }
        }
    }

    // Clipped above the action strip, so a long state never runs under the actions
    Item {
        anchors {
            top: appIcon.bottom
            topMargin: Theme.paddingMedium
            left: parent.left
            leftMargin: Theme.paddingLarge
            right: parent.right
            rightMargin: Theme.paddingLarge
            bottom: coverBackground.coverActionArea.top
        }
        clip: true

        Column {
            id: statusColumn
            width: parent.width
            spacing: Theme.paddingSmall

            // Generating: busy indicator and one line instead of the counters
            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                size: BusyIndicatorSize.Small
                visible: coverBackground.generating
                running: visible && coverBackground.status === Cover.Active
            }
            Label {
                visible: coverBackground.generating
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
                text: qsTr("Answer running")
            }

            Label {
                visible: !coverBackground.generating && coverBackground.actionsRequired > 0
                width: parent.width
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.highlightColor
                text: qsTr("%n action(s) required", "", coverBackground.actionsRequired)
            }
            Label {
                visible: !coverBackground.generating && !coverBackground.hasActiveProviders
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("No provider set up")
            }
            Label {
                visible: !coverBackground.generating && coverBackground.todosOn && coverBackground.openTodoCount > 0
                width: parent.width
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.highlightColor
                text: qsTr("%n open to-do(s)", "", coverBackground.openTodoCount)
            }
            Label {
                visible: !coverBackground.generating && coverBackground.hasActiveProviders
                width: parent.width
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("%n chat(s)", "", coverBackground.conversationCount)
            }
            Label {
                visible: !coverBackground.generating && coverBackground.nextEventText !== ""
                width: parent.width
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.primaryColor
                text: coverBackground.nextEventText
            }
        }
    }

    // Lipstick lays the actions out side by side (one column each); Silica's stock covers use
    // one or two. Three fit and are used while a provider is set up and the to-do list is on or
    // something waits for the user; exactly one list is enabled at a time (pattern of
    // jolla-clock / jolla-mediaplayer). The third action is "Review" while actions are required,
    // else "New to-do". Claude Generated
    // While an answer runs anywhere (also in a chat the user has left, see "keep generating" in
    // CLAUDE.md), the third action is Stop instead of New to-do / Review; the status area shows
    // "Answer running" then anyway. Claude Generated
    readonly property bool thirdAction: todosOn || actionsRequired > 0

    CoverActionList {
        enabled: coverBackground.generating

        CoverAction {
            iconSource: "image://theme/icon-cover-new"
            onTriggered: coverBackground.newChatRequested()
        }
        CoverAction {
            iconSource: "image://theme/icon-m-person"
            onTriggered: coverBackground.assistantRequested()
        }
        CoverAction {
            iconSource: "image://theme/icon-cover-cancel"
            onTriggered: coverBackground.stopRequested()
        }
    }

    CoverActionList {
        enabled: !coverBackground.generating && coverBackground.hasActiveProviders && coverBackground.thirdAction

        CoverAction {
            iconSource: "image://theme/icon-cover-new"
            onTriggered: coverBackground.newChatRequested()
        }
        CoverAction {
            iconSource: "image://theme/icon-m-person"
            onTriggered: coverBackground.assistantRequested()
        }
        CoverAction {
            iconSource: coverBackground.actionsRequired > 0 ? "image://theme/icon-cover-play"
                                                            : "image://theme/icon-m-acknowledge"
            onTriggered: coverBackground.triggerThirdAction()
        }
    }

    // To-do list switched off and nothing waiting: no third action
    CoverActionList {
        enabled: !coverBackground.generating && coverBackground.hasActiveProviders && !coverBackground.thirdAction

        CoverAction {
            iconSource: "image://theme/icon-cover-new"
            onTriggered: coverBackground.newChatRequested()
        }
        CoverAction {
            iconSource: "image://theme/icon-m-person"
            onTriggered: coverBackground.assistantRequested()
        }
    }

    // No provider: a chat cannot be answered, but a to-do can still be written down or reviewed
    CoverActionList {
        enabled: !coverBackground.generating && !coverBackground.hasActiveProviders && coverBackground.thirdAction

        CoverAction {
            iconSource: coverBackground.actionsRequired > 0 ? "image://theme/icon-cover-play"
                                                            : "image://theme/icon-m-acknowledge"
            onTriggered: coverBackground.triggerThirdAction()
        }
    }

    function triggerThirdAction() {
        if (actionsRequired > 0) reviewRequested()
        else newTodoRequested()
    }
}
