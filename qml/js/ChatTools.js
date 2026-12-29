// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Chat-history tools for the assistant: chat_list / chat_search / chat_read. They let the
// assistant read earlier conversations (earlier assistant days and, if the user allows it,
// normal chats) from the app's own database. Provider functions come from ChatPage as
// cfg.chats = { enabled, list(limit), search(text, limit), read(id) } and are synchronous.
// Read only. Claude Generated.

var CHAT_READ_LIMIT = 8000;   // characters of one conversation returned by chat_read
var CHAT_SNIPPET = 220;       // characters of a message shown in chat_search

function chatToolDefinitions(chats) {
    if (!chats || !chats.enabled) return [];
    return [
        { type: "function", function: {
            name: "chat_list",
            description: "List the user's earlier conversations with this app (assistant days and chats), newest first. Returns id, date, kind, title and message count.",
            parameters: { type: "object", properties: {
                limit: { type: "number", description: "How many conversations, 1-40. Default 15.", default: 15 }
            }, required: [] } } },
        { type: "function", function: {
            name: "chat_search",
            description: "Find messages in earlier conversations that contain a text. Returns conversation id, date, who wrote it and a snippet; a message shared by several conversations is listed once.",
            parameters: { type: "object", properties: {
                query: { type: "string", description: "Text to look for, case-insensitive." },
                limit: { type: "number", description: "How many hits, 1-30. Default 10.", default: 10 }
            }, required: ["query"] } } },
        { type: "function", function: {
            name: "chat_read",
            description: "Read one earlier conversation by its id (from chat_list or chat_search). Long conversations are cut off, newest part kept.",
            parameters: { type: "object", properties: {
                id: { type: "number", description: "The conversation id." }
            }, required: ["id"] } } }
    ];
}

function isChatTool(name) {
    return typeof name === 'string' && name.indexOf("chat_") === 0;
}

function _chatDate(ms) {
    if (!ms) return "?";
    var d = new Date(ms);
    var p = function(n) { return (n < 10 ? "0" : "") + n; };
    return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate()) + " " + p(d.getHours()) + ":" + p(d.getMinutes());
}

function _chatClamp(value, def, max) {
    var n = parseInt(value, 10);
    if (isNaN(n) || n < 1) n = def;
    return Math.min(n, max);
}

// Entry point. callback(text, isError)
function executeChatTool(chats, name, args, callback) {
    if (!chats || !chats.enabled) { callback("Chat history access is not enabled in Settings → Assistant.", true); return; }
    args = args || {};
    if (name === "chat_list") {
        var list = chats.list(_chatClamp(args.limit, 15, 40));
        callback(list.length ? list.map(function(c) {
            return "#" + c.id + "  " + _chatDate(c.last_activity) + "  [" + c.kind + "]  " + c.name + "  (" + c.message_count + " messages)";
        }).join("\n") : "No earlier conversations.", false);
    } else if (name === "chat_search") {
        var q = String(args.query || "").trim();
        if (!q) { callback("chat_search called without a query", true); return; }
        var hits = chats.search(q, _chatClamp(args.limit, 10, 30));
        callback(hits.length ? hits.map(function(h) {
            var text = String(h.message).replace(/\s+/g, " ").trim();
            var at = text.toLowerCase().indexOf(q.toLowerCase());
            var from = Math.max(0, at - 60);
            // A message shared by branches is one hit (SimpleDatabase.searchMessagesForTool). Claude Generated
            var also = h.other_chats && h.other_chats.length ? " (also in #" + h.other_chats.join(", #") + ")" : "";
            return "#" + h.conversation_id + also + "  " + _chatDate(h.timestamp) + "  [" + h.kind + "] " + h.name + "  " + (h.role === "user" ? "user" : "assistant")
                   + ": " + (from > 0 ? "…" : "") + text.substring(from, from + CHAT_SNIPPET);
        }).join("\n") : "No matching messages.", false);
    } else if (name === "chat_read") {
        var id = parseInt(args.id, 10);
        if (isNaN(id)) { callback("chat_read needs the numeric conversation id", true); return; }
        var msgs = chats.read(id);
        if (!msgs.length) { callback("No messages in conversation #" + id + ".", true); return; }
        var lines = msgs.map(function(m) {
            return (m.role === "user" ? "User" : "Assistant") + " (" + _chatDate(m.timestamp) + "): " + String(m.message).trim();
        });
        var text = lines.join("\n\n");
        if (text.length > CHAT_READ_LIMIT) text = "[earlier part cut off]\n…" + text.substring(text.length - CHAT_READ_LIMIT);
        callback(text, false);
    } else {
        callback("Unknown chat tool: " + name, true);
    }
}
