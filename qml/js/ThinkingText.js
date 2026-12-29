// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Small rules for the model's thinking shown above an answer (ChatPage, SimpleDatabase): the size
// limit of the stored text, the part shown while it is written, the word count. No QML, no texts.
// How it is read from a stream: ApiAbstraction.js "The model's thinking". Claude Generated
.pragma library

var MAX_STORED = 60000;              // characters in messages.thinking, marker included
var CUT_MARKER = "\n\n[…]";
var TAIL_MIN = 1600;                 // more than 8 lines, also in landscape
var TAIL_STEP = 800;

// The text as it is stored: the beginning, with a marker where it was cut. Claude Generated
function cap(text) {
    var t = String(text || "");
    if (t.length <= MAX_STORED) return t;
    var end = MAX_STORED - CUT_MARKER.length;
    var c = t.charCodeAt(end - 1);
    if (c >= 0xD800 && c <= 0xDBFF) end--;   // not between the halves of a character
    return t.substring(0, end) + CUT_MARKER;
}

// The end of the thinking for the live block. Laying out the whole text for every token would get
// slower and slower; the start of the part moves only every TAIL_STEP characters, else the lines
// would wrap anew with each token. Claude Generated
function tail(text) {
    var t = String(text || "");
    var start = Math.floor((t.length - TAIL_MIN) / TAIL_STEP) * TAIL_STEP;
    if (start <= 0) return t;
    var nl = t.indexOf("\n", start), space = t.indexOf(" ", start);
    if (nl >= 0 && nl < start + 300) start = nl + 1;
    else if (space >= 0 && space < start + 300) start = space + 1;
    return t.substring(start);
}

// Claude Generated
function countWords(text) {
    var m = String(text || "").match(/\S+/g);
    return m ? m.length : 0;
}
