// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// The rules behind the chat's status line (components/GenerationStatus.qml): what the running
// answer is doing, for how long, and how fast. No QML, no texts, no clock: the caller passes the
// time in ms. Tested by tests/qml/tool_stream_test.qml. Claude Generated
.pragma library

var SLOW_HINT_MS = 60000;      // no token for this long: the "slow model" line (on-device server)
var RATE_MIN_MS = 2000;        // no tokens/s before this much text time: the number would jump
var CHARS_PER_TOKEN = 4;       // the same estimate as Compaction.js

// State of one answer. Claude Generated
function create(now) {
    return { startedAt: now, phase: "waiting", roundAt: now, firstTextAt: 0, text: "", thinking: "", progress: null };
}

/**
 * What happened. kind: the kinds of ApiAbstraction's progressCallback ('request', 'reading',
 * 'thinking', 'toolcall', 'tool'), of its streamCallback ('text', 'log', 'retract') and of its
 * thinkingCallback ('thinking' with the text, 'unthink' = its 'retract').
 * data: the text, the prompt progress ('reading') or the number of characters ('retract', 'unthink').
 * @returns {boolean} true when the phase changed. Claude Generated
 */
function apply(state, kind, now, data) {
    var before = state.phase;
    if (kind === "request") {
        state.phase = "waiting";
        state.roundAt = now;
        state.firstTextAt = 0;
        state.text = "";
        state.progress = null;
    } else if (kind === "text") {
        if (!data) return false;
        state.phase = "text";
        if (!state.firstTextAt) state.firstTextAt = now;
        state.text += data;
    } else if (kind === "retract") {
        state.text = state.text.substring(0, Math.max(0, state.text.length - data));
    } else if (kind === "reading") {
        // Late or repeated reports never hide text that has already come
        if (state.phase === "waiting" || state.phase === "reading") { state.phase = "reading"; state.progress = data; }
    } else if (kind === "thinking" || kind === "toolcall" || kind === "tool") {
        state.phase = kind;
        if (kind === "thinking" && data) state.thinking += data;
    } else if (kind === "unthink") {
        state.thinking = state.thinking.substring(0, Math.max(0, state.thinking.length - data));
    }
    return state.phase !== before;
}

// "0:42", "12:05", "1:02:05". Claude Generated
function formatElapsed(ms) {
    var s = Math.max(0, Math.floor(ms / 1000));
    var h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60;
    s = s % 60;
    return (h ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (s < 10 ? "0" : "") + s;
}

// Claude Generated
function countWords(text) {
    var t = String(text || "").trim();
    return t ? t.split(/\s+/).length : 0;
}

// Estimated tokens per second (characters / 4), 0 = not known yet. Claude Generated
function tokensPerSecond(chars, ms) {
    return ms < RATE_MIN_MS ? 0 : chars / CHARS_PER_TOKEN / (ms / 1000);
}

// Percent of the prompt the server has read, -1 = unknown. bmoe-server counts `processed` without
// the reused part (`cache`). Claude Generated
function percentRead(progress) {
    if (!progress || !(progress.total > 0)) return -1;
    var toRead = progress.total - (progress.cache || 0);
    if (!(toRead > 0)) return 100;
    return Math.max(0, Math.min(100, Math.floor(100 * (progress.processed || 0) / toRead)));
}

// What the status line shows now. localServer: the on-device server answers. Claude Generated
function view(state, now, localServer) {
    var silent = state.phase === "waiting" || state.phase === "reading";
    return {
        phase: state.phase,
        elapsed: formatElapsed(now - state.startedAt),
        // of the answer's current round, or of the thinking since the question
        words: state.phase === "text" ? countWords(state.text) : (state.phase === "thinking" ? countWords(state.thinking) : 0),
        rate: state.phase === "text" ? tokensPerSecond(state.text.length, now - state.firstTextAt) : 0,
        percent: state.phase === "reading" ? percentRead(state.progress) : -1,
        slow: !!localServer && silent && now - state.roundAt >= SLOW_HINT_MS
    };
}
