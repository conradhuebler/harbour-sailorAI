// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Headless tests: folder tools in normal chats (foldersOnly), selection, prompt hint, write guard,
// tool lines. Claude Generated
import QtQuick
import "../../qml/js/LLMApi.js" as L

Item {
    property int fails: 0
    function check(name, cond, info) {
        if (!cond) fails++
        console.log((cond ? "PASS " : "FAIL ") + name + (info !== undefined ? "  [" + info + "]" : ""))
    }
    function names(defs) { return defs.map(function(d) { return d.function.name }).join(",") }

    Component.onCompleted: {
        var all = [
            { id: "1", name: "Notes", type: "nextcloud", server: "https://x", user: "u", password: "p", path: "Notes", writeAllowed: true },
            { id: "2", name: "Docs", type: "local", path: "/home/defaultuser/Documents" },
            { name: "Old", type: "nextcloud", server: "https://x", user: "u", password: "p", path: "Old", writeAllowed: false },
            { id: "4", name: "Off", type: "local", path: "/x", enabled: false }
        ]
        var usable = L.usableFolders(all)
        check("usable drops disabled", usable.length === 3)

        // parse / text roundtrip
        check("parse empty = off", L.parseChatFolderAccess("") === null && L.parseChatFolderAccess(null) === null)
        check("parse invalid = off", L.parseChatFolderAccess("{bad") === null)
        check("parse all", L.parseChatFolderAccess('{"all":true}').all === true)
        var sel = L.parseChatFolderAccess('{"ids":["2","name:Old"]}')
        check("parse ids", sel.all === false && sel.ids.join("|") === "2|name:Old")
        check("text off", L.chatFolderAccessText(null) === "")
        check("text roundtrip", L.chatFolderAccessText(L.parseChatFolderAccess(L.chatFolderAccessText({ all: false, ids: ["1"] }))) === '{"ids":["1"]}')
        check("key id / name", L.chatFolderKey(all[0]) === "1" && L.chatFolderKey(all[2]) === "name:Old")

        // selection
        check("selection off", L.chatFolderSelection(usable, null).length === 0)
        check("selection all", L.chatFolderSelection(usable, { all: true }).length === 3)
        var chosen = L.chatFolderSelection(usable, sel)
        check("selection ids", chosen.map(function(f) { return f.name }).join(",") === "Docs,Old")
        check("selection drops removed", L.chatFolderSelection(usable, { all: false, ids: ["99", "4"] }).length === 0)

        // definitions: foldersOnly with a full assistant cfg still gives only folder tools
        var calendarLike = { enabled: true, writeAllowed: true, list: function() {}, create: function() {} }
        var cfgFull = { folders: usable, localList: function(p, cb) { cb([], null) },
                        calendar: calendarLike, mail: { enabled: true }, chats: { enabled: true },
                        memory: { enabled: true }, todos: { enabled: true, unattended: false } }
        var assistantNames = names(L.assistantToolDefinitions(cfgFull))
        check("assistant mode keeps other tools", assistantNames.indexOf("calendar_") >= 0 && assistantNames.indexOf("todo_") >= 0, assistantNames)
        cfgFull.foldersOnly = true
        var onlyNames = names(L.assistantToolDefinitions(cfgFull))
        check("foldersOnly: only folder tools", onlyNames === "folder_list,folder_read,folder_search,folder_write", onlyNames)

        var cfgSel = { foldersOnly: true, folders: chosen, localList: function(p, cb) { cb([{ name: "a.md", isFolder: false, size: 3 }], null) } }
        var defs = L.assistantToolDefinitions(cfgSel)
        check("selected read-only folders: no write tool", names(defs) === "folder_list,folder_read,folder_search", names(defs))
        var desc = defs[0].function.parameters.properties.folder.description
        check("description names only chosen", desc.indexOf("Docs") >= 0 && desc.indexOf("Old") >= 0 && desc.indexOf("Notes") < 0, desc)
        check("no folders -> no tools", L.assistantToolDefinitions({ foldersOnly: true, folders: [] }).length === 0)

        var wdefs = L.assistantToolDefinitions({ foldersOnly: true, folders: usable })
        var w = wdefs.filter(function(d) { return d.function.name === "folder_write" })[0]
        check("write: overwrite in schema, default false", w.function.parameters.properties.overwrite.type === "boolean"
              && w.function.parameters.properties.overwrite.default === false
              && w.function.parameters.required.indexOf("overwrite") < 0)
        check("write description names writable", w.function.description.indexOf("writable: Notes") >= 0, w.function.description)

        // execute: refusal of non-folder tools in foldersOnly mode
        var out = null
        var calCalled = false
        cfgFull.calendar.list = function() { calCalled = true }
        L.executeAssistantTool(cfgFull, "calendar_events", { from: "2026-12-21" }, function(t, e) { out = { t: t, e: e } })
        check("foldersOnly refuses calendar", out && out.e === true && !calCalled && out.t.indexOf("not available") >= 0, out && out.t)
        out = null
        L.executeAssistantTool(cfgSel, "todo_add", { title: "x" }, function(t, e) { out = { t: t, e: e } })
        check("foldersOnly refuses todo", out && out.e === true, out && out.t)
        out = null
        L.executeAssistantTool(cfgSel, "folder_list", { folder: "Docs", path: "" }, function(t, e) { out = { t: t, e: e } })
        check("foldersOnly runs folder_list", out && out.e === false && out.t.indexOf("a.md") === 0, out && out.t)
        out = null
        L.executeAssistantTool(cfgSel, "folder_list", { folder: "Notes" }, function(t, e) { out = { t: t, e: e } })
        check("unselected folder unknown", out && out.e === true && out.t.indexOf("Unknown folder") === 0, out && out.t)
        out = null
        L.executeAssistantTool(cfgSel, "folder_write", { folder: "Docs", path: "x.md", content: "hi" }, function(t, e) { out = { t: t, e: e } })
        check("write to device folder refused", out && out.e === true, out && out.t)
        out = null
        L.executeAssistantTool(cfgSel, "folder_write", { folder: "Old", path: "x.md", content: "hi" }, function(t, e) { out = { t: t, e: e } })
        check("write to read-only Nextcloud refused", out && out.e === true && out.t.indexOf("not allowed") >= 0, out && out.t)

        // prompt hint
        var hint = L.chatFolderPromptSection(chosen)
        check("hint names chosen only", hint.indexOf("Docs (device, read only)") >= 0 && hint.indexOf("Old (Nextcloud, read only)") >= 0 && hint.indexOf("Notes") < 0, hint)
        check("hint write rule", hint.indexOf("only when the user asked") >= 0)
        check("hint empty without folders", L.chatFolderPromptSection([]) === "")

        // tool lines
        var tpl = { folder_write: "Ordner %1: schreiben %2", folder_write_overwrite: "Ordner %1: ersetzen %2" }
        check("line write", L.compactToolLine(tpl, "folder_write", { folder: "Notes", path: "a.md" }) === "🔧 Ordner Notes: schreiben a.md")
        check("line overwrite", L.compactToolLine(tpl, "folder_write", { folder: "Notes", path: "a.md", overwrite: true }) === "🔧 Ordner Notes: ersetzen a.md")
        check("line default overwrite", L.compactToolLine({}, "folder_write", { folder: "N", path: "a", overwrite: true }) === "🔧 Folder N: replace a")
        check("line stripped by compaction", L.compactStripToolMarkers("🔧 Folder N: replace a\nAnswer") === "Answer")

        console.log("RESULT: " + fails + " failures")
        Qt.quit()
    }
}
