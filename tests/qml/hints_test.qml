// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless tests: the hint list (qml/js/Hints.js) against the pages. Every hintName used in the
// app must be in the list (else "Show hints again" would not reset it), every listed name must be
// used exactly once, keys are unique and under /SailorAI/hints/, the reset writes the start value
// into every key, and the Sailfish.Tutorial module is not imported. What a hint looks like and
// when it shows needs the device. Claude Generated
import QtQuick
import "../../qml/js/Hints.js" as H

Item {
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function read(rel) {
        var x = new XMLHttpRequest()
        x.open("GET", Qt.resolvedUrl("../../qml/" + rel), false)
        x.send()
        return x.responseText || ""
    }

    Component.onCompleted: {
        var keys = H.keys()
        check("five hints", H.NAMES.length === 5 && keys.length === 5, H.NAMES.join(","))
        var seen = {}, unique = true, prefixed = true, plain = true
        for (var i = 0; i < keys.length; i++) {
            if (seen[keys[i]]) unique = false
            seen[keys[i]] = true
            if (keys[i].indexOf("/SailorAI/hints/") !== 0) prefixed = false
            if (!/^[a-z_]+$/.test(H.NAMES[i])) plain = false
            check("key(" + H.NAMES[i] + ")", H.key(H.NAMES[i]) === keys[i], keys[i])
        }
        check("keys unique", unique)
        check("keys under /SailorAI/hints/", prefixed)
        check("names are plain dconf path parts", plain)
        check("unknown name has no key", H.key("nope") === "" && H.key("") === "" && !H.isKnown("nope"))

        // shown twice: counter values START..LIMIT
        check("limit 2, start 1", H.LIMIT === 2 && H.START === 1)
        check("remaining", H.remaining(1) === 2 && H.remaining(2) === 1 && H.remaining(3) === 0
              && H.remaining(0) === 2 && H.remaining(undefined) === 2 && H.remaining(99) === 0)

        // reset: every key gets START, exactly once
        var written = {}, calls = 0
        var n = H.resetAll(function(key, value) { calls++; written[key] = (written[key] || 0) + (value === H.START ? 1 : 100); return true })
        var allOnce = true
        for (i = 0; i < keys.length; i++) if (written[keys[i]] !== 1) allOnce = false
        check("reset covers every key once with START", n === 5 && calls === 5 && allOnce, JSON.stringify(written))
        check("reset counts only written keys", H.resetAll(function(key) { return key === keys[0] }) === 1)

        // the pages: hintName literals against the list
        var files = ["pages/ChatsTab.qml", "pages/ConversationListPage.qml", "pages/AssistantTab.qml",
                     "pages/ChatPage.qml", "pages/ChatOptionsPage.qml", "pages/TodoTab.qml", "pages/AboutPage.qml",
                     "pages/GettingStartedPage.qml", "pages/ReviewPage.qml", "pages/SettingsPage.qml",
                     "components/AppHint.qml", "components/ProposalView.qml", "components/ProposalCard.qml"]
        var used = {}, total = 0, readOk = true, tutorial = false, ownCounter = false
        for (i = 0; i < files.length; i++) {
            var src = read(files[i])
            if (src.length < 100) { readOk = false; console.log("could not read " + files[i]) }
            if (/^\s*import\s+Sailfish\.Tutorial/m.test(src)) tutorial = true
            if (files[i] !== "components/AppHint.qml" && /FirstTimeUseCounter\s*\{/.test(src)) ownCounter = true
            var re = /hintName:\s*"([^"]*)"/g, m
            while ((m = re.exec(src)) !== null) {
                total++
                used[m[1]] = (used[m[1]] || 0) + 1
                check("hint '" + m[1] + "' (" + files[i] + ") is in the list", H.isKnown(m[1]))
            }
        }
        check("page files readable", readOk)
        check("five hints in the pages", total === 5, total)
        var eachOnce = true
        for (i = 0; i < H.NAMES.length; i++) if (used[H.NAMES[i]] !== 1) eachOnce = false
        check("every listed hint is used exactly once", eachOnce, JSON.stringify(used))
        check("no Sailfish.Tutorial import", !tutorial)
        check("counters only through AppHint", !ownCounter)
        var about = read("pages/AboutPage.qml")
        check("About resets through the list", about.indexOf("Hints.resetAll(") >= 0 && about.indexOf("model: Hints.keys()") >= 0)

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
