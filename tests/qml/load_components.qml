// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: compile check of app QML files that do not need the device (no Sailfish/Nemo
// import). Each file given after "--" is compiled with Qt.createComponent (imports resolved, object
// tree built, nothing instantiated) and reported as "LOAD OK|ERROR <file> <error>".
// Usage: qml6 -platform offscreen tests/qml/load_components.qml -- FILE.qml...
import QtQuick

QtObject {
    Component.onCompleted: {
        var args = Qt.application.arguments
        var files = args.slice(args.indexOf("--") + 1)
        var errors = 0
        for (var i = 0; i < files.length; i++) {
            var url = "file://" + files[i]
            var c = Qt.createComponent(url)
            if (c.status === Component.Ready) {
                console.log("LOAD OK " + files[i])
            } else {
                errors++
                console.log("LOAD ERROR " + files[i] + " " + c.errorString().replace(/\n/g, " | "))
            }
        }
        console.log("RESULT: " + errors + " failures")
        Qt.quit()
    }
}
