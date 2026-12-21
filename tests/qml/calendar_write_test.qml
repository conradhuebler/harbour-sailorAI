// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless tests of calendar_create in CalendarTools.js (via LLMApi.js, as ChatPage uses it):
// events go only into the one calendar the user chose; every other case refuses with a clear
// text and never calls create(). The Nemo calendar API (NotebookModel, calendarUid, save) is
// mocked: it cannot run on the desktop. Claude Generated
import QtQuick
import "../../qml/js/LLMApi.js" as L

Item {
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }

    // Mock cfg.calendar as ChatPage builds it
    function mkCal(opts) {
        var c = {
            enabled: opts.enabled !== false,
            writeAllowed: opts.writeAllowed === true,
            writeNotebook: opts.writeNotebook || "",
            created: [],
            notebooks: function() { return opts.notebooks || [] },
            list: function(f, t, cb) { cb([], null) },
            create: function(ev, cb) { c.created.push(ev); cb(opts.createOk !== false, opts.createMsg || "") }
        }
        return c
    }
    property var books: [
        { uid: "nb-work", name: "Work", readOnly: false },
        { uid: "nb-exch", name: "Exchange", readOnly: true },
        { uid: "nb-def", name: "Personal", readOnly: false, isDefault: true }
    ]
    function run(cal, args) {
        var out = null
        L.executeAssistantTool({ folders: [], calendar: cal }, "calendar_create", args, function(text, isError) {
            out = { text: text, err: isError }
        })
        return out
    }
    function toolNames(cal) {
        return L.assistantToolDefinitions({ folders: [], calendar: cal }).map(function(d) { return d.function.name })
    }
    function createDesc(cal) {
        var d = L.assistantToolDefinitions({ folders: [], calendar: cal }).filter(function(d) { return d.function.name === "calendar_create" })
        return d.length ? d[0].function.description : ""
    }
    property var ev: ({ title: "Dentist", start: "2026-12-22T09:00" })

    Component.onCompleted: {
        var r, cal

        // Offering
        check("switch off: no calendar_create", toolNames(mkCal({ writeAllowed: false, writeNotebook: "nb-work", notebooks: books })).indexOf("calendar_create") < 0)
        check("switch on, none chosen: tool still offered", toolNames(mkCal({ writeAllowed: true, notebooks: books })).indexOf("calendar_create") >= 0)
        check("description names the chosen calendar", createDesc(mkCal({ writeAllowed: true, writeNotebook: "nb-work", notebooks: books })).indexOf("\"Work\"") >= 0)
        check("description without calendar says why", createDesc(mkCal({ writeAllowed: true, notebooks: books })).indexOf("No calendar is chosen") >= 0)

        // Refusals: nothing reaches create()
        cal = mkCal({ writeAllowed: false, writeNotebook: "nb-work", notebooks: books }); r = run(cal, ev)
        check("refuse: switch off", r.err === true && r.text.indexOf("switched off") >= 0 && cal.created.length === 0, r.text)
        cal = mkCal({ writeAllowed: true, writeNotebook: "", notebooks: books }); r = run(cal, ev)
        check("refuse: no calendar chosen", r.err === true && r.text.indexOf("No calendar is chosen") >= 0
              && r.text.indexOf("Settings → Assistant") >= 0 && cal.created.length === 0, r.text)
        cal = mkCal({ writeAllowed: true, writeNotebook: "nb-exch", notebooks: books }); r = run(cal, ev)
        check("refuse: read-only calendar", r.err === true && r.text.indexOf("read-only") >= 0 && r.text.indexOf("Exchange") >= 0 && cal.created.length === 0, r.text)
        cal = mkCal({ writeAllowed: true, writeNotebook: "nb-gone", notebooks: books }); r = run(cal, ev)
        check("refuse: calendar missing", r.err === true && r.text.indexOf("no longer exists") >= 0 && cal.created.length === 0, r.text)
        cal = mkCal({ writeAllowed: true, writeNotebook: "nb-work", notebooks: [] }); r = run(cal, ev)
        check("refuse: calendar list empty/unloaded", r.err === true && r.text.indexOf("not available") >= 0 && cal.created.length === 0, r.text)
        cal = mkCal({ enabled: false, writeAllowed: true, writeNotebook: "nb-work", notebooks: books }); r = run(cal, ev)
        check("refuse: calendar access off", r.err === true && cal.created.length === 0, r.text)
        cal = mkCal({ writeAllowed: true, writeNotebook: "nb-work" }); cal.notebooks = undefined; r = run(cal, ev)
        check("refuse: no notebooks() function", r.err === true && cal.created.length === 0, r.text)

        // Success: the chosen notebook, never the default one
        cal = mkCal({ writeAllowed: true, writeNotebook: "nb-work", notebooks: books }); r = run(cal, ev)
        check("success: not an error", r.err === false, r.text)
        check("success: result names the calendar", r.text.indexOf("in calendar \"Work\"") >= 0, r.text)
        check("success: create got the chosen uid", cal.created.length === 1 && cal.created[0].notebookUid === "nb-work",
              cal.created.length ? cal.created[0].notebookUid : "no call")
        check("success: not the default calendar", cal.created.length === 1 && cal.created[0].notebookUid !== "nb-def")

        // Failure from the device layer is passed on, not reported as created
        cal = mkCal({ writeAllowed: true, writeNotebook: "nb-work", notebooks: books, createOk: false, createMsg: "Could not save" }); r = run(cal, ev)
        check("device failure passed on", r.err === true && r.text.indexOf("Could not save") >= 0 && r.text.indexOf("Created") < 0, r.text)

        // Bad arguments still refused before create()
        cal = mkCal({ writeAllowed: true, writeNotebook: "nb-work", notebooks: books }); r = run(cal, { title: "", start: "x" })
        check("bad args refused", r.err === true && cal.created.length === 0, r.text)

        // System prompt line
        check("prompt line empty when switch off", L.calendarWritePromptLine(mkCal({ writeAllowed: false, writeNotebook: "nb-work", notebooks: books })) === "")
        var line = L.calendarWritePromptLine(mkCal({ writeAllowed: true, writeNotebook: "nb-work", notebooks: books }))
        check("prompt line names the calendar", line.indexOf("\"Work\"") >= 0, line)
        line = L.calendarWritePromptLine(mkCal({ writeAllowed: true, notebooks: books }))
        check("prompt line without calendar says how to fix", line.indexOf("Settings → Assistant") >= 0, line)

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
