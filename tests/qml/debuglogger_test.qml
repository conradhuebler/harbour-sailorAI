// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated (Dec 23, 2026): headless checks of DebugLogger.js: the stored debug level is read
// with parseDebugLevel (level 0 "None" stays 0; "parseInt(value) || 1" made it 1), level 0 silences,
// the log-file sink keeps at least level 2, and the API abstraction layer's copy (identical file)
// works without a sink.
import QtQuick
import "../../qml/js/DebugLogger.js" as D
import "../../api-abstraction-layer/src/js/DebugLogger.js" as D2

Item {
    property int failures: 0
    function check(name, cond, info) {
        if (cond) console.log("PASS " + name)
        else { failures++; console.log("FAIL " + name + (info !== undefined ? "  [" + info + "]" : "")) }
    }

    Component.onCompleted: {
        // parseDebugLevel: strings (ConfigurationValue) and numbers
        check("level \"0\" stays 0", D.parseDebugLevel("0") === 0)
        check("level 0 (number) stays 0", D.parseDebugLevel(0) === 0)
        check("levels 1-3", D.parseDebugLevel("1") === 1 && D.parseDebugLevel("2") === 2 && D.parseDebugLevel(3) === 3)
        check("invalid -> 1", D.parseDebugLevel("") === 1 && D.parseDebugLevel(undefined) === 1 && D.parseDebugLevel("x") === 1
              && D.parseDebugLevel("7") === 1 && D.parseDebugLevel("-1") === 1)
        check("old rule was the bug", (parseInt("0") || 1) === 1)

        // level 0 silences: nothing reaches a sink-free logger; with a sink the level is held at 2
        D.setSink(null)
        D.setDebugLevel(D.parseDebugLevel("0"))
        check("setDebugLevel(0) gives 0 without a log file", D.getDebugLevel() === 0, D.getDebugLevel())
        var lines = []
        D.setSink(function(level, comp, msg) { lines.push(level + " " + msg) })
        D.setDebugLevel(D.parseDebugLevel("0"))
        check("log file on: level held at 2 (log file keeps working)", D.getDebugLevel() === 2, D.getDebugLevel())
        D.logError("T", "e1"); D.logInfo("T", "i1"); D.logVerbose("T", "v1")
        check("log file on: error and info lines stored, verbose not", lines.length === 2 && lines[0] === "ERROR e1" && lines[1] === "DEBUG i1", JSON.stringify(lines))
        D.setSink(null)
        D.setDebugLevel(0)
        lines = []
        D.logError("T", "e2")
        check("level 0, sink off: nothing stored", lines.length === 0 && D.getDebugLevel() === 0)
        D.setDebugLevel(1)

        // the abstraction layer's copy: same functions, works without a sink
        check("abstraction copy has the sink hook and parseDebugLevel", typeof D2.setSink === "function" && typeof D2.parseDebugLevel === "function")
        D2.setDebugLevel(0)
        check("abstraction copy: level 0 without a sink", D2.getDebugLevel() === 0)
        D2.logError("T", "silent")   // must not throw without a sink
        D2.setDebugLevel(1)
        check("abstraction copy: default level 1", D2.getDebugLevel() === 1)

        console.log("RESULT: " + failures + " failures")
        Qt.exit(failures === 0 ? 0 : 1)
    }
}
