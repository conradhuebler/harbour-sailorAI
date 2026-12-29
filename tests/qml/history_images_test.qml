// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: headless checks for the re-sent history photo (Compaction.js historyImagePick,
// ApiAbstraction.js _nativeHistoryMessages / _buildToolLoopRequest, EndpointBuilder customMessages,
// LLMApi.encodeImages fallback). Run:
//   QML_XHR_ALLOW_FILE_READ=1 QT_LOGGING_RULES="js.debug=true;qml.debug=true" QT_FORCE_STDERR_LOGGING=1 \
//     qml6 -platform offscreen tst_history_images.qml
import QtQuick 2.0
import "../../qml/js/LLMApi.js" as LLMApi
import "../../qml/js/DateUtils.js" as DateUtils

Item {
    id: root
    property int failures: 0
    property int checks: 0

    function ok(cond, name) {
        checks++;
        if (cond) console.log("PASS " + name);
        else { failures++; console.log("FAIL " + name); }
    }

    function hist(n) {
        // n entries alternating user/bot, ids 1..n
        var h = [];
        for (var i = 0; i < n; i++) h.push({ role: i % 2 === 0 ? "user" : "bot", message: "m" + (i + 1), id: i + 1 });
        return h;
    }

    function testPick() {
        var h = hist(8);   // ids 1..8, users at 1,3,5,7
        // photo on id 3 (6 entries back from the end: indices 2..7 are the window) -> picked
        var p = LLMApi.historyImagePick(h, { 3: ["/a.jpg", "/b.jpg"] });
        ok(p && p.index === 2 && p.id === 3, "pick: image message 6 entries back is picked");
        ok(p && p.paths.length === 1 && p.paths[0] === "/a.jpg", "pick: cap 1 keeps only the first image");
        // photo on id 1 (8 back) -> outside the window of 6
        ok(LLMApi.historyImagePick(h, { 1: ["/a.jpg"] }) === null, "pick: image message 8 entries back is not picked");
        // two image messages -> the newest one
        var p2 = LLMApi.historyImagePick(h, { 5: ["/old.jpg"], 7: ["/new.jpg"] });
        ok(p2 && p2.id === 7 && p2.paths[0] === "/new.jpg", "pick: newest image message wins");
        // bot entries and entries without id are ignored
        var h2 = [{ role: "user", message: "x", id: 0 }, { role: "bot", message: "y", id: 2 }];
        ok(LLMApi.historyImagePick(h2, { 0: ["/x.jpg"], 2: ["/y.jpg"] }) === null, "pick: no id / bot entry -> nothing");
        ok(LLMApi.historyImagePick([], { 1: ["/x.jpg"] }) === null, "pick: empty history");
        ok(LLMApi.historyImagePick(h, {}) === null, "pick: no images at all");
        ok(LLMApi.historyImagePick(h, { 7: ["/x.jpg"] }, 6, 0) === null, "pick: cap 0 disables");
        ok(LLMApi.HISTORY_IMAGE_WINDOW === 6 && LLMApi.HISTORY_IMAGE_CAP === 1, "pick: constants 6 / 1");
    }

    function histWithImage() {
        return [
            { role: "user", message: "What is on this flyer?", id: 1, images: [{ data: "QUJD", mimeType: "image/jpeg" }] },
            { role: "bot", message: "A Christmas market, 14:00-16:30.", id: 2 }
        ];
    }

    function testNativeHistory() {
        var o = LLMApi._nativeHistoryMessages("openai", histWithImage());
        ok(o.length === 2 && Array.isArray(o[0].content), "openai: user content is an array");
        ok(o[0].content[0].type === "text" && o[0].content[0].text === "What is on this flyer?", "openai: text part first");
        ok(o[0].content[1].type === "image_url" && o[0].content[1].image_url.url === "data:image/jpeg;base64,QUJD", "openai: image_url data URL");
        ok(o[1].role === "assistant" && o[1].content === "A Christmas market, 14:00-16:30.", "openai: bot -> assistant text");

        var a = LLMApi._nativeHistoryMessages("anthropic", histWithImage());
        ok(a[0].content[0].type === "image" && a[0].content[0].source.type === "base64"
           && a[0].content[0].source.media_type === "image/jpeg" && a[0].content[0].source.data === "QUJD", "anthropic: image block");
        ok(a[0].content[1].type === "text", "anthropic: text block after the image");
        ok(a[1].role === "assistant", "anthropic: bot -> assistant");

        var g = LLMApi._nativeHistoryMessages("gemini", histWithImage());
        ok(g[0].role === "user" && g[0].parts[0].inline_data.mime_type === "image/jpeg" && g[0].parts[0].inline_data.data === "QUJD", "gemini: inline_data");
        ok(g[0].parts[1].text === "What is on this flyer?", "gemini: text part");
        ok(g[1].role === "model" && g[1].parts[0].text.indexOf("Christmas") >= 0, "gemini: bot -> model");

        var ol = LLMApi._nativeHistoryMessages("ollama", histWithImage());
        ok(ol[0].role === "user" && ol[0].content === "What is on this flyer?" && ol[0].images.length === 1 && ol[0].images[0] === "QUJD", "ollama: images array of base64");
        ok(ol[1].role === "assistant" && ol[1].images === undefined, "ollama: bot without images");

        // entries without images stay plain text in every dialect
        var plain = [{ role: "user", message: "hi" }];
        ok(LLMApi._nativeHistoryMessages("openai", plain)[0].content === "hi", "openai: plain entry stays a string");
        ok(LLMApi._nativeHistoryMessages("anthropic", plain)[0].content === "hi", "anthropic: plain entry stays a string");
        ok(LLMApi._nativeHistoryMessages("ollama", plain)[0].images === undefined, "ollama: plain entry has no images");
        ok(LLMApi._messagesHaveImages(histWithImage()) && !LLMApi._messagesHaveImages(plain), "_messagesHaveImages");
        // filterRoleAlternation keeps the entry object (and so its images)
        var f = LLMApi.filterRoleAlternation(histWithImage().concat([{ role: "user", content: "now" }]));
        ok(f[0].images && f[0].images.length === 1, "filterRoleAlternation keeps images");
    }

    function testRequestData() {
        // Non-tool path of generate(): native messages handed over as customMessages/customContents
        var prov = { type: "openai", features: { supportsStreaming: true } };
        var msgs = LLMApi._nativeHistoryMessages("openai", histWithImage().concat([{ role: "user", content: "Make a schedule" }]));
        var rd = LLMApi.buildRequestData(prov, "gemma", [], { customMessages: msgs, streaming: true, systemPrompt: "SYS" });
        var hasImg = false;
        for (var i = 0; i < rd.messages.length; i++)
            if (Array.isArray(rd.messages[i].content) && rd.messages[i].content[1] && rd.messages[i].content[1].type === "image_url") hasImg = true;
        ok(hasImg, "buildRequestData openai customMessages keeps image_url");
        ok(rd.messages[rd.messages.length - 1].content === "Make a schedule", "buildRequestData openai: current prompt last");

        var oprov = { type: "ollama" };
        var omsgs = LLMApi._nativeHistoryMessages("ollama", histWithImage().concat([{ role: "user", content: "Make a schedule" }]));
        var ord = LLMApi.buildRequestData(oprov, "gemma", [], { customMessages: omsgs, streaming: false });
        var firstUser = null;
        for (var j = 0; j < ord.messages.length; j++) if (ord.messages[j].role === "user") { firstUser = ord.messages[j]; break; }
        ok(firstUser && firstUser.images && firstUser.images[0] === "QUJD", "buildRequestData ollama: history images kept");
        ok(ord.messages[ord.messages.length - 1].images === undefined, "buildRequestData ollama: current prompt without images");

        var gprov = { type: "gemini" };
        var gmsgs = LLMApi._nativeHistoryMessages("gemini", histWithImage().concat([{ role: "user", content: "Make a schedule" }]));
        var grd = LLMApi.buildRequestData(gprov, "gemini", [], { customContents: gmsgs });
        ok(grd.contents.length === 3 && grd.contents[0].parts[0].inline_data, "buildRequestData gemini customContents keeps inline_data");
    }

    function testToolLoop() {
        var api = new LLMApi.ApiAbstraction(null);
        var tools = [{ type: "function", function: { name: "todo_add", description: "Add", parameters: { type: "object", properties: { title: { type: "string" } } } } }];
        var wm = [
            { role: "user", content: "What is on this flyer?", images: [{ data: "QUJD", mimeType: "image/png" }] },
            { role: "assistant", content: "A market." },
            { role: "user", content: "Add a to-do for it" }
        ];
        var o = api._buildToolLoopRequest("openai", "gemma", wm, tools, { systemPrompt: "SYS" });
        ok(o.messages[0].role === "system", "tool loop openai: system first");
        ok(o.messages[1].content[1].image_url.url === "data:image/png;base64,QUJD", "tool loop openai: history image_url");
        ok(o.messages[3].content === "Add a to-do for it", "tool loop openai: current prompt text");
        ok(o.tools && o.tools.length === 1 && o.tool_choice === "auto", "tool loop openai: tools still offered");

        var a = api._buildToolLoopRequest("anthropic", "claude", wm, tools, { systemPrompt: "SYS" });
        ok(a.messages[0].content[0].type === "image" && a.messages[0].content[0].source.media_type === "image/png", "tool loop anthropic: image block");
        ok(a.tools && a.tools[0].name === "todo_add", "tool loop anthropic: tools still offered");

        var g = api._buildToolLoopRequest("gemini", "gemini", wm, tools, {});
        ok(g.contents[0].parts[0].inline_data.data === "QUJD", "tool loop gemini: inline_data");
        ok(g.tools && g.tool_config.function_calling_config.mode === "AUTO", "tool loop gemini: tools still offered");

        var ol = api._buildToolLoopRequest("ollama", "gemma", wm, tools, { systemPrompt: "SYS" });
        ok(ol.messages[1].images && ol.messages[1].images[0] === "QUJD", "tool loop ollama: images on the history user message");
        ok(ol.messages[3].images === undefined, "tool loop ollama: current prompt without images");
        ok(ol.tools && ol.tools.length === 1, "tool loop ollama: tools still offered");

        // assistant entries with images (should not happen) are not given image blocks
        var plain = api._buildToolLoopRequest("openai", "m", [{ role: "user", content: "x" }], tools, {});
        ok(plain.messages[0].content === "x", "tool loop openai: plain user stays a string");
    }

    // Fallback: a missing file yields no image (ChatPage.attachHistoryImages then sends text only);
    // an existing file is encoded.
    function testEncodeFallback(done) {
        LLMApi.encodeImages(["/nonexistent/does-not-exist.jpg"], function(enc) {
            ok(enc && enc.length === 0, "encode: missing file -> no image (text-only fallback)");
            LLMApi.encodeImages([Qt.resolvedUrl("../../icons/86x86/harbour-sailorAI.png").toString()], function(enc2) {
                ok(enc2 && enc2.length === 1 && enc2[0].mimeType === "image/png" && enc2[0].data.length > 100, "encode: existing png encoded");
                done();
            });
        });
    }

    // Claude Generated: the stamp of a user message depends only on its stored timestamp
    function testStamp() {
        var ts = new Date(2026, 11, 29, 18, 25, 41).getTime();
        var a = DateUtils.stampMessage("Hallo", ts);
        ok(/^\[\S+ 2026-12-29 18:25 [^\]]+\] Hallo$/.test(a), "stamp: form, got " + a);
        ok(a === DateUtils.stampMessage("Hallo", ts + 10000), "stamp: same text within the minute");
        ok(DateUtils.stampMessage("Hallo", 0) === "Hallo", "stamp: no timestamp -> unchanged");
    }

    Component.onCompleted: {
        try {
            testStamp();
            testPick();
            testNativeHistory();
            testRequestData();
            testToolLoop();
        } catch (e) {
            failures++;
            console.log("FAIL exception: " + e + " " + (e.stack || ""));
        }
        testEncodeFallback(function() {
            console.log("checks: " + checks);
            console.log("RESULT: " + failures + " failures");
            Qt.quit();
        });
    }
}
