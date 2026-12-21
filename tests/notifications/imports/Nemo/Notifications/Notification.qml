// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated
// Stub of Nemo.Notifications Notification: logs publish(), counts close().
import QtQuick
QtObject {
    enum Urgency { Low, Normal, Critical }
    property string appName; property string appIcon; property string summary; property string body
    property string previewSummary; property string previewBody; property int urgency: 1
    property var timestamp; property var remoteActions: []
    property int published: 0; property int closed: 0
    function publish() { published++; console.log("NOTIFY summary=[" + summary + "] body=[" + body + "] preview=[" + previewSummary + "] actions=" + JSON.stringify(remoteActions.map(function(a){return a.name+":"+a.method+"("+a.arguments+")"}))) }
    function close() { closed++ }
}
