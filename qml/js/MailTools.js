// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Mail tools for the agent loop: mail_list / mail_search / mail_read over the Sailfish OS mail
// store (all accounts), through components/MailAccess.qml passed in as cfg.mail:
//   { enabled, accounts(), list(accountId, limit, unreadOnly, cb), search(accountId, query, limit, cb), read(id, cb) }
// Read-only: no sending, deleting or marking as read. Claude Generated.

var MAIL_READ_LIMIT = 8000; // characters of a message body returned to the model

function mailToolDefinitions(mail) {
    if (!mail || !mail.enabled) return [];
    var account = { type: "number", description: "Optional account id from mail_accounts. Default: all accounts." };
    return [
        { type: "function", function: {
            name: "mail_accounts",
            description: "List the user's mail accounts (id, name, address).",
            parameters: { type: "object", properties: {}, required: [] } } },
        { type: "function", function: {
            name: "mail_list",
            description: "List the newest mails in the inbox of the user's mail accounts, read and unread. Returns id, date, sender, subject and a short preview.",
            parameters: { type: "object", properties: {
                account: account,
                limit: { type: "number", description: "How many mails, 1-30. Default 10.", default: 10 },
                unread_only: { type: "boolean", description: "Only unread mails. Default false.", default: false }
            }, required: [] } } },
        { type: "function", function: {
            name: "mail_search",
            description: "Find mails (in all folders of the account) whose sender, recipients or subject contain a text. Returns id, date, sender, subject and a short preview.",
            parameters: { type: "object", properties: {
                account: account,
                query: { type: "string", description: "Text to look for." },
                limit: { type: "number", description: "How many mails, 1-30. Default 10.", default: 10 }
            }, required: ["query"] } } },
        { type: "function", function: {
            name: "mail_read",
            description: "Read the text of one mail by its id (from mail_list or mail_search). Long mails are cut off.",
            parameters: { type: "object", properties: {
                id: { type: "number", description: "The mail id." }
            }, required: ["id"] } } }
    ];
}

function isMailTool(name) {
    return typeof name === 'string' && name.indexOf("mail_") === 0;
}

function _mailLimit(value) {
    var n = parseInt(value, 10);
    if (isNaN(n) || n < 1) n = 10;
    return Math.min(n, 30);
}

function _mailDate(ms) {
    if (!ms) return "?";
    var d = new Date(ms);
    var p = function(n) { return (n < 10 ? "0" : "") + n; };
    return d.getFullYear() + "-" + p(d.getMonth() + 1) + "-" + p(d.getDate()) + " " + p(d.getHours()) + ":" + p(d.getMinutes());
}

function _mailLines(messages) {
    return messages.map(function(m) {
        var line = "#" + m.id + "  " + _mailDate(m.date) + "  " + (m.read ? "" : "[unread] ")
                 + (m.from || m.address) + " — " + m.subject;
        if (m.preview) line += "\n    " + String(m.preview).replace(/\s+/g, " ").trim();
        return line;
    }).join("\n");
}

// Entry point. callback(text, isError)
function executeMailTool(mail, name, args, callback) {
    if (!mail || !mail.enabled) { callback("Mail access is not enabled in Settings → Assistant.", true); return; }
    args = args || {};
    var account = (args.account === undefined || args.account === null || isNaN(parseInt(args.account, 10))) ? -1 : parseInt(args.account, 10);
    if (name === "mail_accounts") {
        var list;
        try {
            list = mail.accounts();
        } catch (e) {
            callback("Could not read the mail accounts: " + e, true);
            return;
        }
        callback(list.length ? list.map(function(a) { return "#" + a.id + "  " + a.name + "  <" + a.address + ">  [" + a.state + "]"; }).join("\n") : "No mail accounts.", false);
    } else if (name === "mail_list") {
        mail.list(account, _mailLimit(args.limit), args.unread_only === true, function(messages, err) {
            if (err) callback(err, true);
            else callback(messages.length ? _mailLines(messages) : "No mails.", false);
        });
    } else if (name === "mail_search") {
        var q = String(args.query || "").trim();
        if (!q) { callback("mail_search called without a query", true); return; }
        mail.search(account, q, _mailLimit(args.limit), function(messages, err) {
            if (err) callback(err, true);
            else callback(messages.length ? _mailLines(messages) : "No matching mails.", false);
        });
    } else if (name === "mail_read") {
        var id = parseInt(args.id, 10);
        if (isNaN(id)) { callback("mail_read needs the numeric mail id", true); return; }
        mail.read(id, function(m, err) {
            if (err) { callback(err, true); return; }
            var text = m.body && m.body.length ? m.body : "(no text; the mail body may not be downloaded yet)";
            if (text.length > MAIL_READ_LIMIT) text = text.substring(0, MAIL_READ_LIMIT) + "\n\n[cut off after " + MAIL_READ_LIMIT + " characters]";
            var to = (m.to && m.to.length) ? "\nTo: " + m.to.join(", ") : "";
            callback("From: " + m.from + to + "\nDate: " + _mailDate(m.date) + "\nSubject: " + m.subject + "\n\n" + text, false);
        });
    } else {
        callback("Unknown mail tool: " + name, true);
    }
}
