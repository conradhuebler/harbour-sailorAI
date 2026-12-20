// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Scans the login QR code of Nextcloud (Settings → Security → create app password) and returns
// server, user name and app password. Uses the system QR filter (Amber.QrFilter, package
// qr-filter-qml-plugin), the same component Whisperfish uses for its device-link scanner.
// Format (Nextcloud login flow): nc://login/user:<name>&password:<app password>&server:<url>
// Claude Generated.

import QtQuick 2.2
import Sailfish.Silica 1.0
import Amber.QrFilter 1.0
import QtMultimedia 5.6

Page {
    id: page

    signal scanned(string server, string user, string password)

    property string hint: ""
    property bool done: false

    allowedOrientations: Orientation.Portrait

    // Returns { server, user, password } or null if the text is not a Nextcloud login code.
    // Values are URL-encoded in the code; the keys are matched at '&' boundaries.
    function parseLogin(text) {
        var prefix = "nc://login/"
        if (!text || text.indexOf(prefix) !== 0) return null
        var out = {}
        var parts = text.substring(prefix.length).split("&")
        for (var i = 0; i < parts.length; i++) {
            var sep = parts[i].indexOf(":")
            if (sep <= 0) continue
            var key = parts[i].substring(0, sep)
            var value = parts[i].substring(sep + 1)
            try { value = decodeURIComponent(value) } catch (e) { /* keep raw */ }
            out[key] = value
        }
        if (!out.server || !out.user || !out.password) return null
        return { server: out.server, user: out.user, password: out.password }
    }

    onStatusChanged: {
        if (status === PageStatus.Active) camera.start()
        else if (status === PageStatus.Inactive) camera.stop()
    }

    PageHeader {
        id: header
        title: qsTr("Scan QR code")
    }

    VideoOutput {
        id: videoOutput
        source: camera
        fillMode: VideoOutput.PreserveAspectFit
        anchors {
            top: header.bottom
            horizontalCenter: parent.horizontalCenter
        }
        width: parent.width - Theme.paddingLarge * 2
        height: width
        filters: [ qrFilter ]

        MouseArea {
            anchors.fill: parent
            onClicked: {
                camera.unlock()
                camera.searchAndLock()
            }
        }
    }

    Label {
        anchors {
            top: videoOutput.bottom
            topMargin: Theme.paddingLarge
            left: parent.left
            right: parent.right
            leftMargin: Theme.horizontalPageMargin
            rightMargin: Theme.horizontalPageMargin
        }
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
        color: page.hint.length > 0 ? Theme.errorColor : Theme.secondaryColor
        text: page.hint.length > 0
              ? page.hint
              : qsTr("Hold the camera over the QR code that Nextcloud shows when you create an app password.")
    }

    QrFilter {
        id: qrFilter
        onResultChanged: {
            if (page.done || result.length === 0) return
            var login = page.parseLogin(result)
            if (login) {
                page.done = true
                page.scanned(login.server, login.user, login.password)
                pageStack.pop()
            } else {
                // Never echo the scanned text: it may contain a password
                page.hint = qsTr("This is not a Nextcloud login code.")
            }
        }
    }

    Camera {
        id: camera
        position: Camera.BackFace
        captureMode: Camera.CaptureStillImage
        exposure.exposureMode: Camera.ExposureAuto
        flash.mode: Camera.FlashOff
    }
}
