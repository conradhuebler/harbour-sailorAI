// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: the list of interaction hints (CLAUDE.md "Hints"). One name per hint; its
// counter is a dconf key under /SailorAI/hints/. components/AppHint.qml counts with Silica's
// FirstTimeUseCounter (limit LIMIT, start value START: a hint shows while START <= count <= LIMIT,
// that is twice). "Show hints again" (AboutPage) writes START into every key of this list, so a
// hint that is not listed here is never reset: tests/qml/hints_test.qml checks the pages against it.
.pragma library

var PREFIX = "/SailorAI/hints/";
var LIMIT = 2;   // FirstTimeUseCounter.limit
var START = 1;   // FirstTimeUseCounter.defaultValue and the value written by the reset

// name -> where it is shown (the comment column is documentation only)
var NAMES = [
    "chats_pulley",        // ChatsTab: the pull-down menu
    "tab_swipe",           // ConversationListPage (tab host): swipe between the tabs
    "assistant_sources",   // AssistantTab: the Sources row
    "proposal_card",       // ChatPage: first chat with an open proposal card
    "chat_folder_access"   // ChatOptionsPage: the "Folder access" switch
];

// Claude Generated: true for a name of the list
function isKnown(name) {
    return NAMES.indexOf(String(name)) >= 0;
}

// Claude Generated: dconf key of a hint; "" for an unknown name, which keeps the counter (and so
// the hint) off: FirstTimeUseCounter does not start without a key
function key(name) {
    return isKnown(name) ? PREFIX + name : "";
}

// Claude Generated: the keys of all hints, in list order
function keys() {
    var out = [];
    for (var i = 0; i < NAMES.length; i++) out.push(PREFIX + NAMES[i]);
    return out;
}

// Claude Generated: how often a hint with this counter value is still shown
function remaining(count) {
    var c = parseInt(count, 10);
    if (isNaN(c)) c = START;
    if (c < START) c = START;
    return c > LIMIT ? 0 : LIMIT - c + 1;
}

// Claude Generated: "Show hints again": calls setter(key, START) for every hint and returns the
// number of keys the setter reported as written (setter returns true)
function resetAll(setter) {
    var all = keys();
    var done = 0;
    for (var i = 0; i < all.length; i++) {
        if (setter(all[i], START) === true) done++;
    }
    return done;
}
