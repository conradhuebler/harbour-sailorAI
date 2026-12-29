.pragma library
// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated
// Mock of qml/js/LLMApi.js for notifications_test.qml: records calls, answers with `answer` or fails.
var answer = "";
var fail = false;
var calls = [];
function getProviderAlias(id) { return id === "p" ? { name: "P" } : null }
function requestTimeoutMs(id, baseMs) { return baseMs }
function newCancelToken() { return {} }
function cancelGeneration(t) { return 0 }
function withTemporaryWebToolOverride(a, s, f, fn) { calls.push({ alias: a, web: [s, f] }); fn() }
function generateContent(alias, model, prompt, history, cb, err, stream, options) {
    var c = calls[calls.length - 1]; c.prompt = prompt; c.options = options; c.stream = stream; c.model = model
    if (fail) err("boom"); else cb(answer)
}
