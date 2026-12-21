// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless test of the folder_write guard against a mock WebDAV server that ignores If-None-Match. Claude Generated
import QtQuick
import "../../qml/js/LLMApi.js" as L
Item {
    property int fails: 0
    function check(name, cond, info) { if (!cond) fails++; console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : "")) }
    // Port of mock_webdav_server.py, passed by scripts/run-tests.sh as "-- --port N"
    property int port: { var a = Qt.application.arguments; var i = a.indexOf("--port"); return i >= 0 ? parseInt(a[i + 1]) : 18765 }
    property var cfg: ({ foldersOnly: true, folders: [{ id: "1", name: "Notes", type: "nextcloud", server: "http://127.0.0.1:" + port, user: "u", password: "p", path: "Notes", writeAllowed: true }] })
    function step(args, next) { L.executeAssistantTool(cfg, "folder_write", args, function(t, e) { next(t, e) }) }
    Component.onCompleted: {
        step({ folder: "Notes", path: "exists.md", content: "new" }, function(t, e) {
            check("existing file refused without overwrite", e === true && t.indexOf("already exists") >= 0, t)
            step({ folder: "Notes", path: "fresh.md", content: "x" }, function(t2, e2) {
                check("new file created", e2 === false && t2 === "Created fresh.md.", t2)
                step({ folder: "Notes", path: "exists.md", content: "new", overwrite: true }, function(t3, e3) {
                    check("overwrite=true replaces", e3 === false && t3 === "Replaced exists.md.", t3)
                    step({ folder: "Notes", path: "exists.md", content: "new", overwrite: "true" }, function(t4, e4) {
                        check("overwrite as string does not replace", e4 === true, t4)
                        var x = new XMLHttpRequest(); x.open("GET", "http://127.0.0.1:" + port + "/log")
                        x.onreadystatechange = function() {
                            if (x.readyState !== XMLHttpRequest.DONE) return
                            var log = JSON.parse(x.responseText)
                            var puts = log.filter(function(r) { return r[0] === "PUT" })
                            check("exactly 2 PUTs", puts.length === 2, JSON.stringify(log))
                            check("create PUT carries If-None-Match", puts[0][2] === "*")
                            check("overwrite PUT without If-None-Match and without HEAD", puts[1][2] === null && log[3][0] === "PUT", JSON.stringify(log))
                            console.log("RESULT: " + fails + " failures"); Qt.quit()
                        }
                        x.send()
                    })
                })
            })
        })
    }
}
