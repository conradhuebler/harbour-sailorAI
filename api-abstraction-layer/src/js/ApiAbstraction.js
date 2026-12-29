// Copyright (C) 2025 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Main API Abstraction Layer
// Claude Generated - Universal API abstraction for LLM providers

.pragma library

// Include dependencies
Qt.include("DebugLogger.js")
Qt.include("ConfigLoader.js")
Qt.include("EndpointBuilder.js")
Qt.include("AliasManager.js")

// Module-level state for Gemini streaming buffer
var geminiStreamBuffer = "";

// --- Cancelling a running generation (stop button, docs/UX_REVIEW.md F4) ---------------------
// The caller creates a token with createCancelToken() and passes it as options.cancelToken to
// generate()/generateWithImages(). Every XMLHttpRequest of that generation (the chat request,
// each tool-loop iteration, the Ollama/Jina web-tool calls) is registered on the token.
// cancel(token) marks it cancelled and aborts them. From then on no callback of that generation
// is called any more: late readystate/timeout/error events are dropped, and the tool loop starts
// no further iteration or tool call (results of assistant tools that cannot be aborted, e.g. a
// Nextcloud request, are discarded when they arrive). One token per generation, so a stop in one
// chat never touches a request of another. Claude Generated
function createCancelToken() {
    return { cancelled: false, requests: [] };
}

function _cancelTrack(token, xhr) {
    if (token && xhr) token.requests.push(xhr);
}

function _isCancelled(token) {
    return !!(token && token.cancelled);
}

// XMLHttpRequest.abort() of QML silences the request but leaves the connection open (seen with Qt
// 5.15 and 6.12), so the server never learns of a stop and goes on computing. bmoe-server has
// POST /api/cancel, which ends the turn it is working on, whoever sent it. So it is called only
// when this request has already reported something, that is, when the running turn is this one, not
// while it waits behind another request. Claude Generated
function _stopLocalServer(token) {
    var running = token.localStream;
    token.localStream = null;
    if (!running || running.state.events === 0 || running.state.done || running.state.finishReason) return;
    try {
        var xhr = new XMLHttpRequest();
        xhr.open('POST', localServerRoot(running.url) + "/api/cancel", true);
        xhr.setRequestHeader("Content-Type", "application/json");   // else the server answers 415
        xhr.send("{}");
        logInfo("ApiAbstraction", "On-device server told to stop the running answer");
    } catch (e) {
        logError("ApiAbstraction", "Stopping the on-device server's answer failed: " + e);
    }
}

/**
 * Cancel a generation: abort its in-flight requests and silence its callbacks.
 * @param {object} token - from createCancelToken()
 * @returns {number} number of requests aborted (0 if the token was unknown or already cancelled)
 */
ApiAbstraction.prototype.cancel = function(token) {
    if (!token || token.cancelled) return 0;
    token.cancelled = true;
    var list = token.requests || [];
    token.requests = [];
    var n = 0;
    for (var i = 0; i < list.length; i++) {
        try {
            if (list[i].readyState !== XMLHttpRequest.DONE) n++;
            list[i].abort();
        } catch (e) {
            logError("ApiAbstraction", "Abort failed: " + e);
        }
    }
    _stopLocalServer(token);
    logNormal("ApiAbstraction", "Generation cancelled: " + n + " of " + list.length + " request(s) still running were aborted");
    return n;
};

/**
 * API Abstraction constructor
 * @param {object} config - Loaded API configuration
 */
function ApiAbstraction(config) {
    this.config = config;
    logInfo("ApiAbstraction", "Initialized with " + (config ? Object.keys(config.api_endpoints).length : 0) + " providers");
}

/**
 * Get provider configuration
 * @param {string} providerId - Provider identifier
 * @returns {object|null} Provider configuration
 */
ApiAbstraction.prototype.getProvider = function(providerId) {
    return getProvider(this.config, providerId);
};

/**
 * Get all available provider IDs
 * @returns {array} Array of provider identifiers
 */
ApiAbstraction.prototype.getProviderIds = function() {
    return getProviderIds(this.config);
};

/**
 * Build request object for API call
 * @param {string} providerId - Provider identifier
 * @param {string} model - Model name
 * @param {array} messages - Conversation messages
 * @param {object} [options] - Request options
 * @returns {object|null} Request object or null on error
 */
ApiAbstraction.prototype.buildRequest = function(providerId, model, messages, options) {
    options = options || {};

    var provider = this.getProvider(providerId);
    if (!provider) {
        logError("ApiAbstraction", "Provider '" + providerId + "' not found");
        return null;
    }

    // Build URL
    var endpointType = options.streaming ? 'streaming' : 'chat';
    var urlOptions = {apiKey: options.apiKey};
    var url = buildEndpointUrl(provider, endpointType, {model: model}, urlOptions);
    if (!url) {
        logError("ApiAbstraction", "Failed to build URL for " + endpointType);
        return null;
    }

    // Build headers
    var headers = buildHeaders(provider, options.apiKey);
    if (!headers) {
        logError("ApiAbstraction", "Failed to build headers");
        return null;
    }

    // Build request data
    var requestData = buildRequestData(provider, model, messages, options);

    // Assemble complete request object
    var request = {
        method: 'POST',
        url: url,
        headers: headers,
        data: JSON.stringify(requestData),
        responseType: options.streaming ? 'text' : 'json',
        provider: provider,
        options: options
    };

    logInfo("ApiAbstraction", "Built request for " + providerId + " to " + url);
    return request;
};

/**
 * Send API request with built-in error handling
 * @param {object} request - Request object from buildRequest()
 * @param {function} successCallback - Success callback function
 * @param {function} errorCallback - Error callback function
 * @param {function} [streamCallback] - Streaming callback for live responses
 */
ApiAbstraction.prototype.sendRequest = function(request, successCallback, errorCallback, streamCallback) {
    if (!request || !request.url) {
        logError("ApiAbstraction", "Invalid request object");
        errorCallback && errorCallback("Invalid request object");
        return;
    }

    var xhr = new XMLHttpRequest();
    var provider = request.provider;
    var providerType = provider.type || provider.id || '';
    var isStreaming = Boolean(streamCallback && supportsStreaming(provider) && request.options.streaming);

    // Reset Gemini stream buffer for new request
    if (providerType === 'gemini') {
        geminiStreamBuffer = "";
    }

    logInfo("ApiAbstraction", "Sending " + request.method + " request to " + request.url);
    logInfo("ApiAbstraction", "Streaming enabled: " + isStreaming);

    xhr.timeout = request.options.timeout || 30000;

    // Track processed length to avoid re-processing streaming chunks
    var processedLength = 0;

    xhr.ontimeout = function() {
        logError("ApiAbstraction", "Request timeout");
        errorCallback && errorCallback("Request timeout");
    };

    xhr.onreadystatechange = function() {
        if (isStreaming && xhr.readyState === XMLHttpRequest.LOADING && xhr.status === 200) {
            // Process only new data since last read
            var responseText = xhr.responseText;
            if (responseText && responseText.length > processedLength) {
                var newText = responseText.substring(processedLength);
                processedLength = responseText.length;
                processStreamingChunk(newText, streamCallback, providerType);
            }
        }

        if (xhr.readyState === XMLHttpRequest.DONE) {
            logInfo("ApiAbstraction", "Request completed - Status: " + xhr.status + ", Length: " + (xhr.responseText ? xhr.responseText.length : 0));

            if (xhr.status === 200) {
                try {
                    if (isStreaming) {
                        // Streaming completion
                        successCallback && successCallback('');
                    } else {
                        // Non-streaming response
                        var response = JSON.parse(xhr.responseText);
                        var content = extractContent(response, provider);
                        successCallback && successCallback(content);
                    }
                } catch (e) {
                    logError("ApiAbstraction", "Failed to parse response: " + e.toString());
                    errorCallback && errorCallback("Failed to parse response: " + e.toString());
                }
            } else {
                logError("ApiAbstraction", "HTTP error " + xhr.status + ": " + xhr.statusText);
                try {
                    var errorResponse = JSON.parse(xhr.responseText);
                    var errorMsg = "HTTP " + xhr.status;
                    if (errorResponse.error) {
                        errorMsg = typeof errorResponse.error === 'string' ? errorResponse.error : (errorResponse.error.message || errorMsg);
                    }
                    errorCallback && errorCallback(errorMsg);
                } catch (e) {
                    errorCallback && errorCallback("HTTP " + xhr.status + ": " + xhr.statusText);
                }
            }
        }
    };

    try {
        xhr.open(request.method, request.url, true);

        // Set headers
        for (var headerName in request.headers) {
            if (request.headers.hasOwnProperty(headerName)) {
                xhr.setRequestHeader(headerName, request.headers[headerName]);
            }
        }

        // Log request details for debugging
        logVerbose("ApiAbstraction", "Request details:");
        logVerbose("ApiAbstraction", "  Method: " + request.method);
        logVerbose("ApiAbstraction", "  URL: " + request.url);
        logVerbose("ApiAbstraction", "  Headers: " + Object.keys(request.headers).length + " headers set");
        logVerbose("ApiAbstraction", "  Body preview: " + request.data.substring(0, 200) + "...");

        xhr.send(request.data);
    } catch (e) {
        logError("ApiAbstraction", "Failed to send request: " + e.toString());
        errorCallback && errorCallback("Failed to send request: " + e.toString());
    }
};

/**
 * Check if provider supports specific feature
 * @param {string} providerId - Provider identifier
 * @param {string} feature - Feature name
 * @returns {boolean} True if feature is supported
 */
ApiAbstraction.prototype.supportsFeature = function(providerId, feature) {
    return supportsFeature(this.config, providerId, feature);
};

/**
 * Get models endpoint URL for provider
 * @param {string} providerId - Provider identifier
 * @returns {string|null} Models URL or null
 */
ApiAbstraction.prototype.getModelsUrl = function(providerId) {
    var provider = this.getProvider(providerId);
    if (!provider) {
        return null;
    }

    return buildEndpointUrl(provider, 'models');
};

/**
 * Fetch available models for provider
 * @param {string} providerId - Provider identifier
 * @param {string} apiKey - API key for authentication
 * @param {function} callback - Callback function with models array
 * @param {function} errorCallback - Error callback function
 */
ApiAbstraction.prototype.fetchModels = function(providerId, apiKey, callback, errorCallback) {
    var provider = this.getProvider(providerId);

    if (!provider) {
        errorCallback && errorCallback("Invalid provider configuration");
        return;
    }

    var providerType = provider.type || provider.id || '';

    // Anthropic has no public models endpoint - return defaultModels directly
    if (providerType === 'anthropic') {
        var defaultModels = provider.defaultModels || [];
        callback && callback(defaultModels);
        return;
    }

    var modelsUrl = this.getModelsUrl(providerId);

    if (!modelsUrl) {
        // No models endpoint - return defaultModels
        callback && callback(provider.defaultModels || []);
        return;
    }

    var xhr = new XMLHttpRequest();
    xhr.timeout = 10000;

    xhr.ontimeout = function() {
        errorCallback && errorCallback("Models fetch timeout");
    };

    xhr.onreadystatechange = function() {
        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (xhr.status === 200) {
                try {
                    var response = JSON.parse(xhr.responseText);
                    var models = extractModels(response, provider);
                    callback && callback(models);
                } catch (e) {
                    errorCallback && errorCallback("Failed to parse models response");
                }
            } else {
                errorCallback && errorCallback("HTTP " + xhr.status);
            }
        }
    };

    try {
        xhr.open('GET', modelsUrl, true);
        var headers = buildHeaders(provider, apiKey);
        for (var headerName in headers) {
            if (headers.hasOwnProperty(headerName)) {
                xhr.setRequestHeader(headerName, headers[headerName]);
            }
        }

        xhr.send();
    } catch (e) {
        errorCallback && errorCallback("Failed to fetch models: " + e.toString());
    }
};

// --- The model's thinking ----------------------------------------------------------------------
// It arrives in a field of its own (delta.reasoning_content / reasoning / thinking of
// OpenAI-compatible servers, message.thinking of Ollama, thinking_delta of Anthropic) or, from a
// server without a reasoning parser, inside the text between <think> tags. It never goes to
// streamCallback and never into a request: the caller gets it through options.thinkingCallback(text,
// kind, count), kind undefined or 'retract' (drop the last `count` characters), and as the second
// argument of the completion callback. Gemini's "thought" parts are not read. Claude Generated
var THINK_TAGS = [["<think>", "</think>"], ["<thinking>", "</thinking>"]];

// State of one answer (one round of the tool loop). Claude Generated
function _newThinkSplitter() {
    return { inside: false, close: "", pending: "", skipSpace: false, answered: false,
             thought: false, gap: false, ticks: 0, fence: false };
}

/**
 * Split the next piece of an answer into { text, thinking }. The pieces may be cut anywhere: a
 * possible start of a tag waits in sp.pending for the next piece, and atEnd releases it. A tag counts
 * anywhere in the text, except right after a backtick or inside a ``` block (an answer about such
 * tags). Without its end tag the rest of the answer is thinking. White space at the start of the
 * thinking, and before the first word of an answer that follows it, is dropped; two thinking spans
 * are separated by an empty line. Claude Generated
 */
function _thinkSplit(sp, piece, atEnd) {
    var out = { text: "", thinking: "" };
    piece = piece || "";

    function put(ch) {
        if (sp.skipSpace) {
            if (/\s/.test(ch)) return;
            sp.skipSpace = false;
        }
        if (sp.inside) {
            if (sp.gap) { out.thinking += "\n\n"; sp.gap = false; }
            sp.thought = true;
            out.thinking += ch;
            return;
        }
        if (ch === "`") {
            sp.ticks++;
            if (sp.ticks === 3) sp.fence = !sp.fence;
        } else {
            sp.ticks = 0;
            if (!sp.answered && /\S/.test(ch)) sp.answered = true;
        }
        out.text += ch;
    }

    // Nothing to look for in this piece: the usual case
    if (!sp.pending && !sp.skipSpace && !sp.gap && piece.indexOf("<") < 0 && piece.indexOf("`") < 0) {
        if (!piece) return out;
        if (sp.inside) {
            sp.thought = true;
            out.thinking = piece;
        } else {
            sp.ticks = 0;
            if (!sp.answered && /\S/.test(piece)) sp.answered = true;
            out.text = piece;
        }
        return out;
    }

    for (var i = 0; i < piece.length; i++) {
        sp.pending += piece.charAt(i);
        while (sp.pending) {
            var wait = false, hit = false;
            if (sp.pending.charAt(0) === "<" && (sp.inside || !(sp.fence || sp.ticks > 0))) {
                for (var t = 0; t < THINK_TAGS.length; t++) {
                    if (sp.inside && THINK_TAGS[t][1] !== sp.close) continue;
                    var tag = sp.inside ? sp.close : THINK_TAGS[t][0];
                    if (sp.pending === tag) {
                        hit = true;
                        sp.close = sp.inside ? "" : THINK_TAGS[t][1];
                        break;
                    }
                    if (tag.indexOf(sp.pending) === 0) wait = true;
                }
            }
            if (hit) {
                sp.pending = "";
                sp.inside = !sp.inside;
                sp.ticks = 0;
                sp.gap = sp.inside && sp.thought;
                sp.skipSpace = sp.inside || !sp.answered;
                break;
            }
            if (wait) break;
            var first = sp.pending.charAt(0);   // no tag starts here
            sp.pending = sp.pending.substring(1);
            put(first);
        }
    }
    if (atEnd) {
        var rest = sp.pending;
        sp.pending = "";
        for (var r = 0; r < rest.length; r++) put(rest.charAt(r));
    }
    return out;
}

// The thinking field of a message or a stream delta, "" if there is none. Claude Generated
function _reasoningOf(d) {
    if (!d) return "";
    if (typeof d.reasoning_content === 'string' && d.reasoning_content) return d.reasoning_content;
    if (typeof d.reasoning === 'string' && d.reasoning) return d.reasoning;
    return typeof d.thinking === 'string' ? d.thinking : "";
}

/**
 * Collects the thinking of a whole answer (all rounds of the tool loop) and passes it on.
 * options: the caller's options (thinkingCallback). Claude Generated
 */
function _newThinkingSink(options, cancelTok) {
    var cb = options && options.thinkingCallback;
    var newPart = false;
    var sink = {
        text: "",
        // The next thinking belongs to another round: an empty line before it
        nextPart: function() { newPart = sink.text.length > 0; },
        add: function(text, kind, count) {
            if (_isCancelled(cancelTok)) return;
            if (kind === 'retract') {
                sink.text = sink.text.substring(0, Math.max(0, sink.text.length - count));
            } else {
                if (!text) return;
                if (newPart) text = "\n\n" + text;
                newPart = false;
                sink.text += text;
            }
            if (!cb) return;
            try { cb(text, kind, count); } catch (e) { logError("ApiAbstraction", "thinkingCallback error: " + e); }
        }
    };
    return sink;
}

/**
 * Reader of a streamed answer outside the tool loop (every type except the on-device server).
 * Takes complete lines only until the end, so that no piece of the text or of a tag is lost when the
 * network cuts a line; Gemini has its own buffer. Claude Generated
 */
function _newPlainStream(providerType, streamCallback, sink) {
    var inline = providerType !== 'gemini' && providerType !== 'anthropic';
    var reader = { type: providerType, consumed: 0, splitter: inline ? _newThinkSplitter() : null };
    reader.content = function(text, atEnd) {
        if (!reader.splitter) { if (text) streamCallback(text); return; }
        var part = _thinkSplit(reader.splitter, text, atEnd);
        if (part.thinking) sink.add(part.thinking);
        if (part.text) streamCallback(part.text);
    };
    reader.thinking = function(text) { sink.add(text); };
    return reader;
}

// Take what is new in xhr.responseText (see _newPlainStream). Claude Generated
function _pumpPlainStream(reader, responseText, atEnd) {
    responseText = responseText || "";
    var end = (atEnd || reader.type === 'gemini') ? responseText.length : responseText.lastIndexOf("\n") + 1;
    if (end > reader.consumed) {
        var part = responseText.substring(reader.consumed, end);
        reader.consumed = end;
        processStreamingChunk(part, reader.content, reader.type, reader.thinking);
    }
    if (atEnd) reader.content("", true);
}

// { text, thinking } of a whole (not streamed) response. Claude Generated
function _splitResponse(response, provider) {
    var type = provider.type || provider.id || '';
    var content = extractContent(response, provider);
    var out = { text: content, thinking: "" };
    if (type === 'gemini') return out;
    if (type === 'anthropic') {
        out.thinking = _anthropicThinking(response);
        return out;
    }
    if (typeof content === 'string') out = _thinkSplit(_newThinkSplitter(), content, true);
    var msg = type === 'ollama' ? response.message : (response.choices && response.choices[0] && response.choices[0].message);
    var field = _reasoningOf(msg);
    if (field) out.thinking = field + (out.thinking ? "\n\n" + out.thinking : "");
    return out;
}

// The thinking blocks of an Anthropic response. Claude Generated
function _anthropicThinking(response) {
    var parts = [];
    var blocks = (response && Array.isArray(response.content)) ? response.content : [];
    for (var i = 0; i < blocks.length; i++) {
        if (blocks[i] && blocks[i].type === 'thinking' && blocks[i].thinking) parts.push(blocks[i].thinking);
    }
    return parts.join("\n\n");
}

/**
 * Process streaming response chunks
 * @param {string} chunkText - New chunk text
 * @param {function} streamCallback - Streaming callback
 * @param {string} providerType - Provider type identifier
 * @param {function} [thinkingCallback] - gets the text of the provider's thinking field
 */
function processStreamingChunk(chunkText, streamCallback, providerType, thinkingCallback) {
    if (!chunkText || chunkText.length === 0) {
        return;
    }

    try {
        if (providerType === 'gemini') {
            // Gemini streaming format - incremental brace-counting parser
            processGeminiStream(chunkText, streamCallback);
        } else if (providerType === 'ollama') {
            // Ollama native API uses NDJSON (one JSON per line, not SSE)
            processNDJSONStream(chunkText, streamCallback, thinkingCallback);
        } else {
            // Standard SSE format (OpenAI, Anthropic, Ollama OpenAI-compat)
            processSSEStream(chunkText, streamCallback, providerType, thinkingCallback);
        }
    } catch (e) {
        logError("ApiAbstraction", "Stream processing error: " + e.toString());
    }
}

/**
 * Process Server-Sent Events streaming
 * @param {string} chunkText - Chunk text
 * @param {function} streamCallback - Streaming callback
 * @param {string} providerType - Provider type for format detection
 * @param {function} [thinkingCallback] - see processStreamingChunk
 */
function processSSEStream(chunkText, streamCallback, providerType, thinkingCallback) {
    var lines = chunkText.split('\n');
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (line.indexOf('data: ') === 0) {
            var jsonData = line.substring(6);
            if (jsonData !== '[DONE]' && jsonData) {
                try {
                    var data = JSON.parse(jsonData);
                    var content = '';
                    var thinking = '';

                    if (providerType === 'anthropic') {
                        // Anthropic streaming format
                        if (data.type === 'content_block_delta' && data.delta && data.delta.text) {
                            content = data.delta.text;
                        } else if (data.type === 'content_block_delta' && data.delta && data.delta.type === 'thinking_delta') {
                            thinking = _reasoningOf(data.delta);
                        }
                    } else {
                        // OpenAI/Ollama streaming format
                        if (data.choices && data.choices[0]) thinking = _reasoningOf(data.choices[0].delta);
                        if (data.choices && data.choices[0] && data.choices[0].delta && data.choices[0].delta.content) {
                            content = data.choices[0].delta.content;
                        } else if (data.type === 'content_block_delta' && data.delta && data.delta.text) {
                            // Fallback: also handle Anthropic format
                            content = data.delta.text;
                        }
                    }

                    if (thinking && thinkingCallback) thinkingCallback(thinking);
                    if (content) {
                        streamCallback && streamCallback(content);
                    }
                } catch (e) {
                    // Partial JSON: does not happen behind _pumpPlainStream (complete lines only)
                }
            }
        }
    }
}

/**
 * Process NDJSON streaming format (Ollama native API)
 * Each line is a complete JSON object: {"message":{"role":"assistant","content":"chunk"},"done":false}
 * @param {string} chunkText - Chunk text
 * @param {function} streamCallback - Streaming callback
 */
function processNDJSONStream(chunkText, streamCallback, thinkingCallback) {
    var lines = chunkText.split('\n');
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (!line) continue;

        try {
            var data = JSON.parse(line);
            var thinking = _reasoningOf(data.message);
            if (thinking && thinkingCallback) thinkingCallback(thinking);
            if (data.message && data.message.content) {
                streamCallback && streamCallback(data.message.content);
            }
        } catch (e) {
            // Partial JSON line: does not happen behind _pumpPlainStream (complete lines only)
        }
    }
}

/**
 * Process Gemini streaming format with brace-counting incremental parser
 * Ported from LLMApi.js brace-counting algorithm
 * @param {string} chunkText - New chunk text
 * @param {function} streamCallback - Streaming callback
 */
function processGeminiStream(chunkText, streamCallback) {
    // Append new chunk to buffer
    geminiStreamBuffer += chunkText;

    // Brace-counting to find complete JSON objects
    var braceCount = 0;
    var inString = false;
    var escaped = false;
    var startIndex = 0;
    var i = 0;

    while (i < geminiStreamBuffer.length) {
        var ch = geminiStreamBuffer.charAt(i);

        if (escaped) {
            escaped = false;
            i++;
            continue;
        }

        if (ch === '\\' && inString) {
            escaped = true;
            i++;
            continue;
        }

        if (ch === '"') {
            inString = !inString;
            i++;
            continue;
        }

        if (!inString) {
            if (ch === '{') {
                if (braceCount === 0) {
                    startIndex = i;
                }
                braceCount++;
            } else if (ch === '}') {
                braceCount--;
                if (braceCount === 0) {
                    // Complete JSON object found
                    var jsonStr = geminiStreamBuffer.substring(startIndex, i + 1);
                    try {
                        var jsonObj = JSON.parse(jsonStr);
                        if (jsonObj.candidates && jsonObj.candidates[0] && jsonObj.candidates[0].content) {
                            var parts = jsonObj.candidates[0].content.parts;
                            if (parts && parts.length > 0 && parts[0].text) {
                                streamCallback && streamCallback(parts[0].text);
                            }
                        }
                    } catch (e) {
                        // Malformed JSON - skip
                    }
                    // Remove processed part from buffer
                    geminiStreamBuffer = geminiStreamBuffer.substring(i + 1);
                    i = 0;
                    startIndex = 0;
                    braceCount = 0;
                    inString = false;
                    escaped = false;
                    continue;
                }
            }
        }
        i++;
    }
}

/**
 * Extract content from API response
 * @param {object} response - API response object
 * @param {object} provider - Provider configuration
 * @returns {string} Extracted content
 */
function extractContent(response, provider) {
    if (!response) {
        return '';
    }

    var providerType = provider.type || provider.id || '';

    if (providerType === 'gemini') {
        // Gemini format
        var geminiResponse = Array.isArray(response) ? response[0] : response;
        if (geminiResponse.candidates && geminiResponse.candidates[0] && geminiResponse.candidates[0].content) {
            return geminiResponse.candidates[0].content.parts[0].text || '';
        }
    } else if (providerType === 'ollama') {
        // Ollama native format: {"message": {"role": "assistant", "content": "text"}, "done": true}
        if (response.message && response.message.content) {
            return response.message.content;
        }
    } else if (providerType === 'anthropic') {
        // Anthropic format
        if (response.content && Array.isArray(response.content)) {
            var textParts = [];
            for (var i = 0; i < response.content.length; i++) {
                var block = response.content[i];
                if (block.type === 'text' && block.text) {
                    textParts.push(block.text);
                }
            }
            return textParts.join('');
        }
    } else {
        // OpenAI-compatible format
        if (response.choices && response.choices[0] && response.choices[0].message) {
            return response.choices[0].message.content || '';
        }
    }

    return '';
}

/**
 * Extract models list from models API response
 * @param {object} response - Models API response
 * @param {object} provider - Provider configuration
 * @returns {array} Array of model names
 */
function extractModels(response, provider) {
    if (!response) {
        return [];
    }

    var providerType = provider.type || provider.id || '';
    var models = [];

    if (providerType === 'gemini') {
        // Gemini format
        if (response.models) {
            for (var i = 0; i < response.models.length; i++) {
                var model = response.models[i];
                if (typeof model === 'string') {
                    models.push(model);
                } else if (model.name) {
                    var modelName = model.name;
                    if (modelName.indexOf('models/') === 0) {
                        modelName = modelName.substring(7);
                    }
                    models.push(modelName);
                    _rememberListedContextWindow(provider, modelName, model);
                }
            }
        }
    } else if (providerType === 'ollama') {
        // Ollama native /api/tags format: {"models": [{"name": "llama3.3", ...}]}
        if (response.models) {
            for (var m = 0; m < response.models.length; m++) {
                var model = response.models[m];
                if (typeof model === 'string') {
                    models.push(model);
                } else if (model.name) {
                    models.push(model.name);
                }
            }
        }
    } else {
        // OpenAI-compatible format (also works for Ollama)
        if (response.data) {
            for (var j = 0; j < response.data.length; j++) {
                var model = response.data[j];
                if (model.id) {
                    models.push(model.id);
                    _rememberListedContextWindow(provider, model.id, model);
                }
            }
        }
    }

    return models;
}

// --- Context window of a model (docs/ASSISTANT.md "Compaction") ------------------------------
// fetchContextWindow() asks the provider for the model's maximum context window, for the
// compaction threshold of every chat (combined with the provider's manual setting in ChatPage). Results are cached per alias+model for the
// app run; an unknown result (0) or a failure is cached for CONTEXT_WINDOW_RETRY_MS only.
// Parsing lives in Compaction.js (compactParseContextWindow), which LLMApi.js includes into the
// same scope; without it (standalone use of this file) every window is unknown. Claude Generated
var CONTEXT_WINDOW_RETRY_MS = 5 * 60 * 1000;   // an unknown/failed result is asked again after this
var CONTEXT_WINDOW_TIMEOUT_MS = 8000;          // one /api/show or models/{id} request
var _contextWindowCache = {};                  // "alias\nmodel" -> { tokens, source, at, pending: [cb] }
var _listedContextWindows = {};                // "alias\nmodel" -> tokens found in the fetched model list

function _contextWindowKey(aliasId, model) {
    return String(aliasId) + "\n" + String(model);
}

function _parseContextWindow(providerType, json, localOllama) {
    if (typeof compactParseContextWindow !== 'function') return 0;
    try {
        return compactParseContextWindow(providerType, json, localOllama) || 0;
    } catch (e) {
        logError("ApiAbstraction", "Context window: parse failed: " + e);
        return 0;
    }
}

// Model lists already fetched by the app (OpenAI-compatible /models, Gemini models) may carry
// a window per entry: remember it, so no extra request is needed. Claude Generated
function _rememberListedContextWindow(provider, modelName, entry) {
    if (!provider || !provider._aliasId || !entry || typeof entry !== 'object') return;
    var t = _parseContextWindow(provider.type || provider._type || '', entry, false);
    if (t > 0) _listedContextWindows[_contextWindowKey(provider._aliasId, modelName)] = t;
}

// True when an Ollama base URL points at ollama.com (cloud): there the model maximum applies.
// Any other host is a self-run server with its own num_ctx. Claude Generated
function _isOllamaCloudUrl(url) {
    var m = /^\s*https?:\/\/([^\/:?#]+)/i.exec(String(url || ""));
    if (!m) return false;
    var host = m[1].toLowerCase();
    return host === "ollama.com" || host.length > 11 && host.substring(host.length - 11) === ".ollama.com";
}

/**
 * The model's maximum context window in tokens; callback(tokens, source) with tokens 0 = unknown.
 * Cached (see above): a cached answer calls back synchronously; while a request for the same
 * alias+model is in flight, further callers are queued on it. Never reports an error: any
 * failure means unknown. Requests: Ollama POST {base}/api/show; Gemini GET {base}/{model};
 * Anthropic GET {base}/models/{model}; local server GET {root}/props; OpenAI-compatible: no request,
 * only the fetched model list.
 * Gemini and Anthropic are unverified (no such provider configured during development).
 * @param {object} [options] - { cancelToken, timeout }
 * Claude Generated
 */
ApiAbstraction.prototype.fetchContextWindow = function(aliasId, model, callback, options) {
    options = options || {};
    var cb = function(tokens, source) {
        if (!callback) return;
        try { callback(tokens, source); } catch (e) { logError("ApiAbstraction", "Context window callback failed: " + e); }
    };
    if (!aliasId || !model) { cb(0, "no model"); return; }
    var key = _contextWindowKey(aliasId, model);
    var now = Date.now();
    var entry = _contextWindowCache[key];
    // A request without any answer for twice its timeout is given up: QML's XMLHttpRequest does
    // not honour xhr.timeout everywhere (it is ignored under qml6 on the desktop, measured), so
    // the timeout is enforced here, on the next call, as well. Claude Generated
    if (entry && entry.pending && entry.settle && now - entry.at > 2 * entry.timeoutMs) {
        var staleXhr = entry.xhr;
        entry.settle(0, "no answer within " + (now - entry.at) + " ms");   // first: abort() calls back synchronously
        try { if (staleXhr) staleXhr.abort(); } catch (e) { /* ignore */ }
    }
    if (entry && entry.pending) { entry.pending.push(cb); return; }
    // The local server may have been restarted with another window: ask again after a while. Claude Generated
    if (entry && ((entry.tokens > 0 && !isLocalAlias(aliasId)) || now - entry.at < CONTEXT_WINDOW_RETRY_MS)) {
        cb(entry.tokens, entry.source + " (cached)");
        return;
    }

    var resolved = resolveAlias(aliasId, this.config);
    if (!resolved) { cb(0, "unknown alias"); return; }
    var providerType = resolved.type || resolved._type || '';
    var apiKey = resolved._apiKey || "";
    var started = now;

    var timeoutMs = options.timeout || CONTEXT_WINDOW_TIMEOUT_MS;
    var settleEntry = { tokens: 0, source: "", at: now, pending: [cb], timeoutMs: timeoutMs, xhr: null, settle: null };
    _contextWindowCache[key] = settleEntry;
    var settled = false;
    function settle(tokens, source) {
        if (settled) return;
        settled = true;
        var waiting = settleEntry.pending || [];
        settleEntry.tokens = tokens > 0 ? tokens : 0;
        settleEntry.source = source;
        settleEntry.at = Date.now();
        settleEntry.pending = null;
        settleEntry.xhr = null;
        settleEntry.settle = null;
        logInfo("ApiAbstraction", "Context window " + aliasId + " / " + model + ": "
                + (settleEntry.tokens > 0 ? settleEntry.tokens + " tokens" : "unknown")
                + " (" + source + ", " + (Date.now() - started) + " ms)");
        for (var i = 0; i < waiting.length; i++) waiting[i](settleEntry.tokens, source);
    }
    settleEntry.settle = settle;

    var listed = _listedContextWindows[key] || 0;
    var base = String(resolved.base_url || "").replace(/\/+$/, "");
    var method = "GET";
    var url = "";
    var body = null;
    var headers = {};
    var localOllama = false;
    if (providerType === 'ollama') {
        localOllama = !_isOllamaCloudUrl(base);
        method = "POST";
        url = base + "/api/show";
        body = JSON.stringify({ model: model });
        headers["Content-Type"] = "application/json";
        // Same rule as the vision check (AliasManager.checkOllamaModelVision): Bearer when a key is set
        if (apiKey) headers["Authorization"] = "Bearer " + apiKey;
    } else if (providerType === LOCAL_TYPE) {
        url = localServerRoot(base) + "/props";   // default_generation_settings.n_ctx. Claude Generated
    } else if (listed > 0) {
        settle(listed, "model list");
        return;
    } else if (providerType === 'gemini') {
        var gm = String(model).indexOf("models/") === 0 ? String(model).substring(7) : String(model);
        url = base + "/" + gm;
        headers["x-goog-api-key"] = apiKey;
    } else if (providerType === 'anthropic') {
        url = base + "/models/" + encodeURIComponent(model);
        headers = buildHeaders(resolved, apiKey);
        delete headers["Content-Type"];
    } else {
        settle(0, "not in the model list");
        return;
    }
    if (!base) { settle(0, "no base URL"); return; }

    var cancelTok = options.cancelToken || null;
    var xhr = new XMLHttpRequest();
    _cancelTrack(cancelTok, xhr);
    settleEntry.xhr = xhr;
    var what = method + " " + url.replace(/([?&]key=)[^&]*/, "$1***");
    xhr.ontimeout = function() { settle(0, what + ": timeout"); };
    xhr.onerror = function() { settle(0, what + ": network error"); };
    xhr.onreadystatechange = function() {
        if (xhr.readyState !== XMLHttpRequest.DONE || settled) return;
        if (_isCancelled(cancelTok)) { settle(0, what + ": cancelled"); return; }
        if (xhr.status !== 200) { settle(0, what + ": HTTP " + xhr.status); return; }
        var json = null;
        try {
            json = JSON.parse(xhr.responseText);
        } catch (e) {
            settle(0, what + ": invalid JSON");
            return;
        }
        var t = _parseContextWindow(providerType, json, localOllama);
        var src = what + (providerType === 'ollama'
                          ? (localOllama ? " (local server: num_ctx)" : " (ollama.com: context_length)")
                          : "");
        settle(t, src + (t > 0 ? "" : ": no window field"));
    };
    try {
        xhr.open(method, url, true);
        xhr.timeout = timeoutMs;
        for (var h in headers) {
            if (headers.hasOwnProperty(h)) xhr.setRequestHeader(h, headers[h]);
        }
        logVerbose("ApiAbstraction", "Context window request: " + what);
        if (body !== null) xhr.send(body); else xhr.send();
    } catch (e) {
        settle(0, what + ": send failed: " + e);
    }
};

/**
 * The cached context window without a request: { tokens, known, pending }. Claude Generated
 */
ApiAbstraction.prototype.cachedContextWindow = function(aliasId, model) {
    var key = _contextWindowKey(aliasId, model);
    var entry = _contextWindowCache[key];
    if (!entry) {
        // Not asked yet, but the fetched model list may already carry it (no request). Claude Generated
        var listed = _listedContextWindows[key] || 0;
        return listed > 0 ? { tokens: listed, known: true, pending: false }
                          : { tokens: 0, known: false, pending: false };
    }
    return { tokens: entry.tokens || 0, known: !entry.pending, pending: !!entry.pending };
};

/**
 * The context window typed by the user for a model (tokens; 0 = Automatic), read through
 * resolveAlias like every other per-request alias value: the model's own override if > 0, else
 * the provider default if > 0, else 0. Without a model only the provider default. Claude Generated
 */
ApiAbstraction.prototype.manualContextWindow = function(aliasId, model) {
    if (!aliasId || !getAlias(aliasId)) return 0;
    var resolved = resolveAlias(aliasId, this.config);
    if (!resolved) return 0;
    return _manualContextWindowFor(resolved._contextWindow, resolved._modelContextWindows, model || "");
};

// --- Alias-based API (primary interface) ---

/**
 * Add a provider alias
 */
ApiAbstraction.prototype.addAlias = function(aliasId, name, type, url, apiKey, port, description, timeout, favoriteModel, enableThinking, contextWindow) {
    return addAlias(aliasId, name, type, url, apiKey, port, description, timeout, favoriteModel, enableThinking, contextWindow);
};

/**
 * Remove a provider alias
 */
ApiAbstraction.prototype.removeAlias = function(aliasId) {
    return removeAlias(aliasId);
};

/**
 * Get all alias IDs
 */
ApiAbstraction.prototype.getAliasIds = function() {
    return getAliasIds();
};

/**
 * Get alias object
 */
ApiAbstraction.prototype.getAlias = function(aliasId) {
    return getAlias(aliasId);
};

/**
 * Update alias
 */
ApiAbstraction.prototype.updateAlias = function(aliasId, name, url, apiKey, description, timeout, favoriteModel, enableThinking, contextWindow) {
    return updateAlias(aliasId, name, url, apiKey, description, timeout, favoriteModel, enableThinking, contextWindow);
};

/**
 * Get availability status
 */
ApiAbstraction.prototype.getAvailability = function(aliasId) {
    return getAvailability(aliasId);
};

/**
 * Check alias availability
 */
ApiAbstraction.prototype.checkAvailability = function(aliasId, callback) {
    return checkAvailability(aliasId, this.config, callback);
};

/**
 * Get cached models for alias
 */
ApiAbstraction.prototype.getAliasModels = function(aliasId) {
    return getModels(aliasId);
};

/**
 * Fetch models for alias from provider API
 */
ApiAbstraction.prototype.fetchModelsForAlias = function(aliasId, callback, errorCallback) {
    return fetchModels(aliasId, this.config, callback, errorCallback);
};

/**
 * Get favorite model for alias
 */
ApiAbstraction.prototype.getFavoriteModel = function(aliasId) {
    return getFavoriteModel(aliasId);
};

/**
 * Set favorite model for alias
 */
ApiAbstraction.prototype.setFavoriteModel = function(aliasId, model) {
    return setFavoriteModel(aliasId, model);
};

/**
 * Get favorite models for alias
 */
ApiAbstraction.prototype.getFavoriteModels = function(aliasId) {
    return getFavoriteModels(aliasId);
};

/**
 * Set favorite models for alias
 */
ApiAbstraction.prototype.setFavoriteModels = function(aliasId, models) {
    return setFavoriteModels(aliasId, models);
};

/**
 * Add a model to favorites for alias
 */
ApiAbstraction.prototype.addFavoriteModel = function(aliasId, model) {
    return addFavoriteModel(aliasId, model);
};

/**
 * Remove a model from favorites for alias
 */
ApiAbstraction.prototype.removeFavoriteModel = function(aliasId, model) {
    return removeFavoriteModel(aliasId, model);
};

/**
 * Check if a model is a favorite for alias
 */
ApiAbstraction.prototype.isFavoriteModel = function(aliasId, model) {
    return isFavoriteModel(aliasId, model);
};

/**
 * Get thinking mode for alias
 */
ApiAbstraction.prototype.getThinkingMode = function(aliasId) {
    return getThinkingMode(aliasId);
};

/**
 * Set thinking mode for alias
 */
ApiAbstraction.prototype.setThinkingMode = function(aliasId, enabled) {
    return setThinkingMode(aliasId, enabled);
};

// Web tools are configured globally (Settings → Web tools), not per alias; there are no
// per-alias web-tool prototype methods. Claude Generated

/**
 * Load aliases from JSON string
 */
ApiAbstraction.prototype.loadAliases = function(jsonStr) {
    return loadAliases(jsonStr, this.config);
};

/**
 * Save aliases to JSON string
 */
ApiAbstraction.prototype.saveAliases = function() {
    return saveAliases();
};

// --- On-device server: thinking and answer length (docs/LOCAL_MODEL.md "Thinking") -------------
// Request fields a server has refused ("aliasId\nfield" -> true, for the app run). Claude Generated
var _localFieldRefused = {};

/**
 * The one place that puts the alias options "Thinking" and "Maximum answer length" into a request, so
 * they hold for every request to a local alias (chat, tool loop, summary, note selection, note audit,
 * mail rating). Other types: unchanged. Off -> chat_template_kwargs.enable_thinking false; Limited ->
 * reasoning_budget_tokens; Free -> nothing. Claude Generated
 */
function _applyLocalOptions(requestData, resolved) {
    var o = resolved._localOptions;
    if (!o) return requestData;
    requestData.max_tokens = o.maxTokens;
    var field = o.thinking === "off" ? "chat_template_kwargs" : (o.thinking === "limited" ? "reasoning_budget_tokens" : "");
    if (field && !_localFieldRefused[resolved._aliasId + "\n" + field])
        requestData[field] = field === "chat_template_kwargs" ? { enable_thinking: false } : o.thinkingBudget;
    return requestData;
}

/**
 * True when the error names the thinking field this request carried: the field is then left out for
 * this alias until the app closes, and the caller sends the request again. Claude Generated
 */
function _localFieldRefusedBy(message, requestData, resolved) {
    if (!resolved._localOptions) return false;
    var field = "";
    if (requestData.reasoning_budget_tokens !== undefined && /reasoning_budget/i.test(message)) field = "reasoning_budget_tokens";
    else if (requestData.chat_template_kwargs !== undefined && /chat_template_kwargs|enable_thinking/i.test(message)) field = "chat_template_kwargs";
    if (!field) return false;
    _localFieldRefused[resolved._aliasId + "\n" + field] = true;
    logNormal("ApiAbstraction", "The server refuses " + field + " (" + String(message).substring(0, 120) + "): asking again without it");
    return true;
}

// Passed to errorCallback when thinking used up the answer limit; ChatPage shows its own text for
// it (isThinkingLimitError). Claude Generated
var THINKING_LIMIT_ERROR = "Only thinking, no answer (finish_reason: length)";

// Claude Generated
function isThinkingLimitError(error) {
    return error === THINKING_LIMIT_ERROR;
}

/** True when an answer ended at its limit with thinking but without any text. Claude Generated */
function thinkingUsedAnswerLimit(finishReason, text, thinking) {
    return finishReason === "length" && !/\S/.test(text || "") && /\S/.test(thinking || "");
}

// The finish reason of a whole (not streamed) OpenAI-format response, or "". Claude Generated
function _finishReasonOf(response) {
    var choice = response && response.choices && response.choices[0];
    return (choice && choice.finish_reason) || "";
}

/**
 * Generate content using an alias (primary API)
 * @param {string} aliasId - Alias identifier
 * @param {string} model - Model name
 * @param {string} prompt - User's text prompt
 * @param {array} history - Conversation history [{role: "user"|"bot", message: string}]
 * @param {function} callback - Success callback (text, thinking): text "" when it was streamed; thinking:
 *   everything the model thought, "" if nothing (_newThinkingSink)
 * @param {function} errorCallback - Error callback
 * @param {function} [streamCallback] - Streaming callback
 * @param {object} [options] - see LLMApi.generateContent; thinkingCallback(text, kind, count)
 */
ApiAbstraction.prototype.generate = function(aliasId, model, prompt, history, callback, errorCallback, streamCallback, options) {
    var resolved = resolveAlias(aliasId, this.config);
    if (!resolved) {
        errorCallback && errorCallback("Unknown provider alias: " + aliasId);
        return;
    }

    var apiKey = resolved._apiKey;
    var providerType = resolved.type || resolved._type || '';

    // Capture caller options before the local `options` below shadows the parameter. Claude Generated
    var callerOptions = options || {};
    // Stop button: also carried into the tool loop via resolved._cancelToken. Claude Generated
    var cancelTok = callerOptions.cancelToken || null;
    resolved._cancelToken = cancelTok;

    // Check API key (Ollama and the local server don't need one)
    if (!apiKey && !isKeylessType(providerType)) {
        errorCallback && errorCallback("No API key configured for alias: " + aliasId);
        return;
    }

    // Build messages array from prompt + history
    var messages = [];

    if (history && Array.isArray(history)) {
        for (var h = 0; h < history.length; h++) {
            var hm = {
                role: history[h].role,
                content: history[h].message || history[h].content
            };
            // A re-sent photo of an earlier user message (ChatPage.attachHistoryImages). Claude Generated
            if (history[h].images && history[h].images.length > 0) hm.images = history[h].images;
            messages.push(hm);
        }
    }

    // Add the current prompt
    if (prompt) {
        messages.push({role: 'user', content: prompt});
    }

    // Apply role alternation filter
    messages = filterRoleAlternation(messages);

    // Tool loop: dispatch to dedicated agent when web tools are enabled.
    // OpenAI-compatible (also the on-device server) and Ollama iterations are streamed, the
    // others answer in one piece; a live "search log" is streamed during the loop. The optional `options` object carries localized tool labels and the
    // configurable iteration cap. Works for Ollama Cloud and Jina AI backends. Claude Generated
    var assistantCfg = (callerOptions && callerOptions.assistant) ? callerOptions.assistant : null;
    var assistantOn = (typeof assistantToolDefinitions === 'function') && assistantToolDefinitions(assistantCfg).length > 0;
    // _noToolLoop: a plain request that is sent again (see _localFieldRefusedBy) stays a plain one,
    // although the caller's web-tool override has ended by then. Claude Generated
    if (!callerOptions._noToolLoop && (resolved._enableWebSearch || resolved._enableWebFetch || assistantOn)) {
        // Assistant tools config (folders, calendar; Settings → Assistant); null when not offered. Claude Generated
        resolved._assistant = assistantOn ? assistantCfg : null;
        resolved._compactTools = callerOptions.compactTools === true;   // economy mode, LocalModel.js. Claude Generated
        // Overlay the global web-tool backend order/keys supplied by ChatPage via options.
        // _webToolOrder is the ordered priority list [{provider, search, fetch}, ...]. No
        // order supplied means no web tool backends — there is deliberately no implicit
        // single-backend default. Claude Generated
        resolved._webToolOrder = (callerOptions && callerOptions.webToolOrder) ? callerOptions.webToolOrder : null;
        resolved._ollamaWebApiKey = (callerOptions && callerOptions.ollamaWebApiKey) ? callerOptions.ollamaWebApiKey : "";
        resolved._jinaApiKey = (callerOptions && callerOptions.jinaApiKey) ? callerOptions.jinaApiKey : "";
        this._generateWithTools(aliasId, resolved, model, messages, callback, errorCallback, streamCallback, options);
        return;
    }

    // Build options
    var options = {
        apiKey: apiKey,
        streaming: Boolean(streamCallback && supportsStreaming(resolved)),
        timeout: resolved._timeout * 3,  // Triple timeout for generation
        enableThinking: resolved._enableThinking,
        temperature: 0.7,
        maxTokens: 2048,
        systemPrompt: callerOptions.systemPrompt
    };

    // A history entry with a re-sent photo: build the provider-native messages here and hand
    // them over like the multimodal path does (customContents for Gemini, else customMessages).
    // Claude Generated
    if (_messagesHaveImages(messages)) {
        var nativeDialect = this._toolDialect(resolved);
        var nativeMsgs = _nativeHistoryMessages(nativeDialect, messages);
        if (nativeDialect === 'gemini') options.customContents = nativeMsgs;
        else options.customMessages = nativeMsgs;
        logInfo("ApiAbstraction", "History carries an image: sending native " + nativeDialect + " messages");
    }

    // Build request
    var endpointType = options.streaming ? 'streaming' : 'chat';
    var url = buildEndpointUrl(resolved, endpointType, {model: model}, {apiKey: apiKey});
    if (!url) {
        errorCallback && errorCallback("Failed to build URL");
        return;
    }

    var headers = buildHeaders(resolved, apiKey);
    var requestData = _applyLocalOptions(buildRequestData(resolved, model, messages, options), resolved);

    // The on-device server is read like a streamed round of the tool loop: it reports errors inside
    // the stream, can take back text, and tells how much of the prompt it has read. Claude Generated
    var lineStream = (options.streaming && providerType === LOCAL_TYPE) ? _newToolLoopStream('openai') : null;
    var sink = _newThinkingSink(callerOptions, cancelTok);
    var progress = function(kind, info) { if (callerOptions.progressCallback) callerOptions.progressCallback(kind, info); };
    if (lineStream) {
        requestData.return_progress = true;
        if (cancelTok) cancelTok.localStream = { state: lineStream, url: resolved.base_url };
    }

    // An error of the server; one that names a thinking field sends the request again. Claude Generated
    var self = this;
    function fail(message) {
        if (_localFieldRefusedBy(message, requestData, resolved)) {
            callerOptions._noToolLoop = true;
            self.generate(aliasId, model, prompt, history, callback, errorCallback, streamCallback, callerOptions);
            return;
        }
        errorCallback && errorCallback(message);
    }

    // Send the request
    var xhr = new XMLHttpRequest();
    _cancelTrack(cancelTok, xhr);
    var isStreaming = options.streaming;

    // Reset Gemini stream buffer for new request
    if (providerType === 'gemini') {
        geminiStreamBuffer = "";
    }

    xhr.timeout = options.timeout;

    var plainStream = isStreaming ? _newPlainStream(providerType, streamCallback, sink) : null;   // Claude Generated

    xhr.ontimeout = function() {
        if (_isCancelled(cancelTok)) return;
        errorCallback && errorCallback("Request timeout");
    };

    xhr.onreadystatechange = function() {
        if (_isCancelled(cancelTok)) return;   // stopped by the user: drop late events. Claude Generated
        if (lineStream && xhr.readyState === XMLHttpRequest.LOADING && xhr.status === 200) {
            _pumpToolLoopStream(lineStream, xhr.responseText, false, streamCallback, progress, sink.add);
            return;
        }
        if (isStreaming && xhr.readyState === XMLHttpRequest.LOADING && xhr.status === 200) {
            _pumpPlainStream(plainStream, xhr.responseText, false);
            return;
        }

        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (xhr.status === 200) {
                if (lineStream) {
                    _pumpToolLoopStream(lineStream, xhr.responseText, true, streamCallback, progress, sink.add);
                    if (_isCancelled(cancelTok)) return;
                    if (lineStream.error) { fail(lineStream.error); return; }
                }
                try {
                    var limitHit = lineStream !== null && thinkingUsedAnswerLimit(lineStream.finishReason, lineStream.content, lineStream.thinking);
                    if (lineStream && lineStream.events === 0) {   // stream:true ignored: one JSON body
                        var plain = JSON.parse(xhr.responseText);
                        if (plain.error) { fail(_errorTextOfBody(xhr.responseText)); return; }
                        var whole = _splitResponse(plain, resolved);
                        limitHit = thinkingUsedAnswerLimit(_finishReasonOf(plain), whole.text, whole.thinking);
                        sink.add(whole.thinking);
                        streamCallback(whole.text, 'text');
                    }
                    if (limitHit) { errorCallback && errorCallback(THINKING_LIMIT_ERROR); return; }
                    if (isStreaming) {
                        if (!lineStream) _pumpPlainStream(plainStream, xhr.responseText, true);
                        if (_isCancelled(cancelTok)) return;
                        callback && callback('', sink.text);
                    } else {
                        var response = JSON.parse(xhr.responseText);
                        var answer = _splitResponse(response, resolved);
                        sink.add(answer.thinking);
                        if (resolved._localOptions && thinkingUsedAnswerLimit(_finishReasonOf(response), answer.text, answer.thinking)) {
                            errorCallback && errorCallback(THINKING_LIMIT_ERROR);
                            return;
                        }
                        callback && callback(answer.text, sink.text);
                    }
                } catch (e) {
                    errorCallback && errorCallback("Failed to parse response: " + e.toString());
                }
            } else {
                    try {
                        var errorResponse = JSON.parse(xhr.responseText);
                        var errorMsg = "HTTP " + xhr.status;
                        if (errorResponse.error) {
                            errorMsg = typeof errorResponse.error === 'string' ? errorResponse.error : (errorResponse.error.message || errorMsg);
                        }
                        fail(errorMsg);
                    } catch (e) {
                        errorCallback && errorCallback("HTTP " + xhr.status + ": " + xhr.statusText);
                    }
                }
            }
        };

        try {
            xhr.open('POST', url, true);
            for (var headerName in headers) {
                if (headers.hasOwnProperty(headerName)) {
                    xhr.setRequestHeader(headerName, headers[headerName]);
                }
            }
            xhr.send(JSON.stringify(requestData));
        } catch (e) {
            errorCallback && errorCallback("Failed to send request: " + e.toString());
        }
    };

    /**
     * Generate content with images using an alias
 * @param {string} aliasId - Alias identifier
 * @param {string} model - Model name
 * @param {string} prompt - User's text prompt
 * @param {array} history - Conversation history
 * @param {array} images - Array of image objects {data: base64string, mimeType: "image/jpeg"}
 * @param {function} callback - Success callback (text, thinking): text "" when it was streamed; thinking:
 *   everything the model thought, "" if nothing (_newThinkingSink)
 * @param {function} errorCallback - Error callback
 * @param {function} [streamCallback] - Streaming callback
 * @param {object} [options] - see LLMApi.generateContent; thinkingCallback(text, kind, count)
 */
ApiAbstraction.prototype.generateWithImages = function(aliasId, model, prompt, history, images, callback, errorCallback, streamCallback, options) {
    var resolved = resolveAlias(aliasId, this.config);
    if (!resolved) {
        errorCallback && errorCallback("Unknown provider alias: " + aliasId);
        return;
    }

    // Capture caller options before the local `options` below shadows the parameter. Claude Generated
    var callerOptions = options || {};
    // Stop button, see createCancelToken(). Claude Generated
    var cancelTok = callerOptions.cancelToken || null;

    var apiKey = resolved._apiKey;
    var providerType = resolved.type || resolved._type || '';

    if (!apiKey && !isKeylessType(providerType)) {
        errorCallback && errorCallback("No API key configured for alias: " + aliasId);
        return;
    }

    if (!images || images.length === 0) {
        // No images - fall back to regular generate, keeping the caller options (system
        // prompt, web-tool order/keys) so the tool loop sees the real config. Claude Generated
        this.generate(aliasId, model, prompt, history, callback, errorCallback, streamCallback, options);
        return;
    }

    // Build messages with images based on provider type
    var messages = [];
    var customContents = null;
    var customMessages = null;
    var ollamaImageArray = null;

    if (providerType === 'gemini') {
        // Gemini multimodal: parts array with inline_data + text
        var parts = [];
        for (var img = 0; img < images.length; img++) {
            parts.push({
                inline_data: {
                    mime_type: images[img].mimeType || "image/jpeg",
                    data: images[img].data
                }
            });
        }
        if (prompt) {
            parts.push({text: prompt});
        }
        customContents = [{role: "user", parts: parts}];

        // Add history as additional contents
        if (history && Array.isArray(history)) {
            // _nativeHistoryMessages keeps a re-sent history photo on its entry. Claude Generated
            var historyContents = _nativeHistoryMessages('gemini', history);
            customContents = historyContents.concat(customContents);
        }
    } else if (providerType === 'anthropic') {
        // Anthropic multimodal: content array with image blocks
        var contentArray = [];
        for (var img = 0; img < images.length; img++) {
            contentArray.push({
                type: "image",
                source: {
                    type: "base64",
                    media_type: images[img].mimeType || "image/jpeg",
                    data: images[img].data
                }
            });
        }
        if (prompt) {
            contentArray.push({type: "text", text: prompt});
        }
        customMessages = [{role: "user", content: contentArray}];

        // Add history
        if (history && Array.isArray(history)) {
            // _nativeHistoryMessages keeps a re-sent history photo on its entry. Claude Generated
            var historyMessages = _nativeHistoryMessages('anthropic', history);
            customMessages = historyMessages.concat(customMessages);
        }
        customMessages = filterRoleAlternation(customMessages);
    } else if (providerType === 'ollama') {
        // Ollama native format: top-level images array with base64 strings
        var ollamaMessages = [];

        if (history && Array.isArray(history)) {
            // _nativeHistoryMessages keeps a re-sent history photo on its entry. Claude Generated
            ollamaMessages = _nativeHistoryMessages('ollama', history);
        }

        if (prompt) {
            ollamaMessages.push({role: "user", content: prompt});
        }

        customMessages = filterRoleAlternation(ollamaMessages);

        // Ollama native: collect base64 strings; EndpointBuilder places them
        // inside the last user message per /api/chat format.
        ollamaImageArray = [];
        for (var img = 0; img < images.length; img++) {
            ollamaImageArray.push(images[img].data);
        }
        logVerbose("ApiAbstraction", "Ollama multimodal: " + ollamaImageArray.length + " image(s) prepared");
    } else {
        // OpenAI multimodal: content array with image_url
        var contentArray = [];
        if (prompt) {
            contentArray.push({type: "text", text: prompt});
        }
        for (var img = 0; img < images.length; img++) {
            contentArray.push({
                type: "image_url",
                image_url: {
                    url: "data:" + (images[img].mimeType || "image/jpeg") + ";base64," + images[img].data
                }
            });
        }
        logVerbose("ApiAbstraction", "OpenAI multimodal: " + images.length + " image(s) prepared");
        customMessages = [{role: "user", content: contentArray}];

        // Add history
        if (history && Array.isArray(history)) {
            // _nativeHistoryMessages keeps a re-sent history photo on its entry. Claude Generated
            var historyMessages = _nativeHistoryMessages('openai', history);
            customMessages = historyMessages.concat(customMessages);
        }
        customMessages = filterRoleAlternation(customMessages);
    }

    // Build options
    var options = {
        apiKey: apiKey,
        streaming: Boolean(streamCallback && supportsStreaming(resolved)),
        timeout: resolved._timeout * 3,
        enableThinking: resolved._enableThinking,
        temperature: 0.7,
        maxTokens: 2048,
        customContents: customContents,
        customMessages: customMessages,
        systemPrompt: callerOptions.systemPrompt
    };

    // Add Ollama images to options (set in ollama branch above)
    if (ollamaImageArray) {
        options.images = ollamaImageArray;
    }

    // Build and send request (reuse the same XHR pattern as generate)
    var endpointType = options.streaming ? 'streaming' : 'chat';
    var url = buildEndpointUrl(resolved, endpointType, {model: model}, {apiKey: apiKey});
    if (!url) {
        errorCallback && errorCallback("Failed to build URL");
        return;
    }

    var headers = buildHeaders(resolved, apiKey);
    var requestData = _applyLocalOptions(buildRequestData(resolved, model, customMessages || [], options), resolved);

    logInfo("ApiAbstraction", "Sending multimodal request to " + providerType + " (" + images.length + " image(s), stream=" + options.streaming + ")");

    var xhr = new XMLHttpRequest();
    _cancelTrack(cancelTok, xhr);
    var isStreaming = options.streaming;

    if (providerType === 'gemini') {
        geminiStreamBuffer = "";
    }

    xhr.timeout = options.timeout;
    var sink = _newThinkingSink(callerOptions, cancelTok);
    var plainStream = isStreaming ? _newPlainStream(providerType, streamCallback, sink) : null;   // Claude Generated

    xhr.ontimeout = function() {
        if (_isCancelled(cancelTok)) return;
        errorCallback && errorCallback("Request timeout");
    };

    xhr.onreadystatechange = function() {
        if (_isCancelled(cancelTok)) return;   // stopped by the user: drop late events. Claude Generated
        if (isStreaming && xhr.readyState === XMLHttpRequest.LOADING && xhr.status === 200) {
            _pumpPlainStream(plainStream, xhr.responseText, false);
            return;
        }

        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (xhr.status === 200) {
                try {
                    if (isStreaming) {
                        _pumpPlainStream(plainStream, xhr.responseText, true);
                        if (_isCancelled(cancelTok)) return;
                        callback && callback('', sink.text);
                    } else {
                        logInfo("generateWithImages", "Response length: " + xhr.responseText.length + ", status: " + xhr.status);
                        var response = JSON.parse(xhr.responseText);
                        var answer = _splitResponse(response, resolved);
                        sink.add(answer.thinking);
                        callback && callback(answer.text, sink.text);
                    }
                } catch (e) {
                    logError("generateWithImages", "Parse error: " + e.toString() + ", response length: " + xhr.responseText.length + ", first 200: " + (xhr.responseText ? xhr.responseText.substring(0, 200) : "empty"));
                    errorCallback && errorCallback("Failed to parse response: " + e.toString());
                }
            } else {
                    try {
                        var errorResponse = JSON.parse(xhr.responseText);
                        var errorMsg = "HTTP " + xhr.status;
                        if (errorResponse.error) {
                            errorMsg = typeof errorResponse.error === 'string' ? errorResponse.error : (errorResponse.error.message || errorMsg);
                        }
                        errorCallback && errorCallback(errorMsg);
                    } catch (e) {
                        errorCallback && errorCallback("HTTP " + xhr.status + ": " + xhr.statusText);
                    }
                }
            }
        };

        try {
            xhr.open('POST', url, true);
            for (var headerName in headers) {
            if (headers.hasOwnProperty(headerName)) {
                xhr.setRequestHeader(headerName, headers[headerName]);
            }
        }
        xhr.send(JSON.stringify(requestData));
    } catch (e) {
        errorCallback && errorCallback("Failed to send request: " + e.toString());
    }
};

// Export constructor for external use
if (typeof module !== 'undefined' && module.exports) {
    module.exports = ApiAbstraction;
}

// --- Ollama web tools (tool loop) ---
// Claude Generated - implements the agent loop for Ollama Cloud web_search / web_fetch
// Docs: https://docs.ollama.com/capabilities/web-search

/**
 * Execute a web tool call (web_search or web_fetch) across the configured backends.
 * Backends (Ollama Cloud, Jina AI) are tried in the user-defined priority order and the
 * call falls back to the next enabled backend whenever one returns an error (network
 * failure, HTTP error, or a missing API key). Returns a compact text representation
 * suitable for appending as a tool message. Claude Generated
 * @param {string} aliasId - Alias identifier (for key resolution)
 * @param {object} resolved - Resolved provider object (carries global web-tool config)
 * @param {string} name - Tool name ('web_search' or 'web_fetch')
 * @param {object} args - Tool arguments
 * @param {function} callback - Called with (text, isError, sources) where sources is an
 *                              array of { title, url } collected from this call (may be []).
 */
ApiAbstraction.prototype.executeToolCall = function(aliasId, resolved, name, args, callback) {
    // Assistant tools (folders, calendar) run against the user's own data, not a web backend. Claude Generated
    if (typeof isAssistantTool === 'function' && isAssistantTool(name)) {
        if (!resolved._assistant) {
            callback("Assistant tools are not enabled.", true, []);
            return;
        }
        logInfo("ApiAbstraction", "executeToolCall " + name + " (assistant)");
        try {
            executeAssistantTool(resolved._assistant, name, args, function(text, isError) {
                callback(text, isError, []);
            });
        } catch (e) {
            // an exception must not leave the agent loop waiting for a result
            logError("ApiAbstraction", "Assistant tool " + name + " threw: " + e);
            callback("The tool failed: " + e, true, []);
        }
        return;
    }
    var backends = this._resolveWebToolBackends(resolved, name);
    var self = this;

    logInfo("ApiAbstraction", "executeToolCall " + name + " → backends=" + JSON.stringify(backends)
            + " (order=" + JSON.stringify(resolved._webToolOrder) + ")");

    if (!backends.length) {
        callback("No web tool backend is enabled for " + name + ". Enable one in Settings → Web tools.", true, []);
        return;
    }

    function tryBackend(idx, lastError) {
        if (idx >= backends.length) {
            callback(lastError || ("No web tool backend succeeded for " + name), true, []);
            return;
        }
        var backend = backends[idx];
        var runner = (backend === 'jina') ? self._executeJinaToolCall : self._executeOllamaToolCall;
        runner.call(self, aliasId, resolved, name, args, function(text, isError, sources) {
            if (isError && idx + 1 < backends.length) {
                logInfo("ApiAbstraction", "Web tool backend '" + backend + "' failed for " + name +
                        " (" + text + "); falling back to '" + backends[idx + 1] + "'");
                tryBackend(idx + 1, text);
            } else {
                callback(text, isError, sources);
            }
        });
    }

    tryBackend(0, null);
};

/**
 * Resolve the ordered list of backend ids that are enabled for a given capability, from the
 * global config (Settings → Web tools). Each order entry carries independent `search` and
 * `fetch` flags; a capability counts as enabled only when its flag is explicitly true, and
 * no configured order means no backends — a backend the user disabled (or never enabled)
 * is never used implicitly. Claude Generated
 * @param {object} resolved
 * @param {string} name - 'web_search' or 'web_fetch'
 * @returns {string[]} ordered backend ids, e.g. ["ollama", "jina"]
 */
ApiAbstraction.prototype._resolveWebToolBackends = function(resolved, name) {
    var order = resolved._webToolOrder;
    var capKey = (name === 'web_fetch') ? 'fetch' : 'search';
    var backends = [];
    if (!order || !order.length) return backends;
    for (var i = 0; i < order.length; i++) {
        var entry = order[i];
        if (entry && entry.provider && entry[capKey] === true) backends.push(entry.provider);
    }
    return backends;
};

/**
 * Execute a web tool call via the Ollama Cloud backend. Claude Generated
 */
ApiAbstraction.prototype._executeOllamaToolCall = function(aliasId, resolved, name, args, callback) {
    // Web-tool key comes only from the global config (Settings → Web tools), never from the
    // chat provider's key — web tools are decoupled from the selected chat provider. Claude Generated
    var webKey = resolved._ollamaWebApiKey || "";

    if (!webKey) {
        callback("Ollama API key required for " + name + ". Set it in Settings → Web tools.", true, []);
        return;
    }

    if (name === 'web_search') {
        var query = (args && args.query) ? String(args.query) : "";
        if (!query) {
            callback("web_search called without a query", true, []);
            return;
        }
        var maxResults = (args && typeof args.max_results === 'number') ? args.max_results : 5;
        if (maxResults < 1) maxResults = 1;
        if (maxResults > 10) maxResults = 10;

        this._ollamaWebCall("/api/web_search", webKey, { query: query, max_results: maxResults }, function(err, response) {
            if (err) {
                callback("web_search failed: " + err, true, []);
                return;
            }
            var results = (response && response.results) ? response.results : [];
            if (!results.length) {
                callback("No web search results for query: " + query, false, []);
                return;
            }
            var lines = ["Web search results for: " + query];
            var srcs = [];
            for (var i = 0; i < results.length; i++) {
                var r = results[i] || {};
                var content = r.content ? String(r.content) : "";
                if (content.length > 600) content = content.substring(0, 600) + "...";
                lines.push("[" + (i + 1) + "] " + (r.title || r.url || "untitled"));
                if (r.url) lines.push("    URL: " + r.url);
                if (content) lines.push("    " + content);
                if (r.url) srcs.push({ title: r.title || r.url, url: r.url });
            }
            callback(lines.join("\n"), false, srcs);
        }, resolved._cancelToken);
    } else if (name === 'web_fetch') {
        var url = (args && args.url) ? String(args.url) : "";
        if (!url) {
            callback("web_fetch called without a url", true, []);
            return;
        }
        this._ollamaWebCall("/api/web_fetch", webKey, { url: url }, function(err, response) {
            if (err) {
                callback("web_fetch failed: " + err, true, []);
                return;
            }
            var content = (response && response.content) ? String(response.content) : "";
            if (content.length > 4000) content = content.substring(0, 4000) + "...";
            var lines = [];
            var fetchTitle = (response && response.title) ? response.title : "";
            if (fetchTitle) lines.push("Title: " + fetchTitle);
            if (url) lines.push("URL: " + url);
            if (content) lines.push(content);
            if (!lines.length) lines.push("(empty response)");
            callback(lines.join("\n"), false, [{ title: fetchTitle || url, url: url }]);
        }, resolved._cancelToken);
    } else {
        callback("Unknown tool: " + name, true, []);
    }
};

/**
 * POST to an Ollama Cloud tool endpoint with bearer auth.
 * @param {string} path - Path (e.g. '/api/web_search')
 * @param {string} apiKey - Bearer token
 * @param {object} body - JSON body
 * @param {function} callback - (error, responseJson)
 */
ApiAbstraction.prototype._ollamaWebCall = function(path, apiKey, body, callback, cancelTok) {
    var url = "https://ollama.com" + path;
    logInfo("ApiAbstraction", "Ollama tool call: POST " + url);
    logVerbose("ApiAbstraction", "Ollama tool body: " + JSON.stringify(body));

    var xhr = new XMLHttpRequest();
    _cancelTrack(cancelTok, xhr);   // stop button (optional token). Claude Generated
    xhr.open("POST", url, true);
    xhr.setRequestHeader("Authorization", "Bearer " + apiKey);
    xhr.setRequestHeader("Content-Type", "application/json");
    xhr.timeout = 30000;

    xhr.ontimeout = function() {
        if (_isCancelled(cancelTok)) return;
        callback("timeout", null);
    };
    xhr.onerror = function() {
        if (_isCancelled(cancelTok)) return;
        callback("network error", null);
    };
    xhr.onreadystatechange = function() {
        if (_isCancelled(cancelTok)) return;
        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (xhr.status === 200) {
                try {
                    callback(null, JSON.parse(xhr.responseText));
                } catch (e) {
                    callback("invalid JSON response: " + e.toString(), null);
                }
            } else {
                var msg = "HTTP " + xhr.status;
                try {
                    var err = JSON.parse(xhr.responseText);
                    if (err && err.error) {
                        msg = typeof err.error === 'string' ? err.error : (err.error.message || msg);
                    }
                } catch (e) { /* keep msg */ }
                callback(msg, null);
            }
        }
    };
    try {
        xhr.send(JSON.stringify(body));
    } catch (e) {
        callback("send failed: " + e.toString(), null);
    }
};

/**
 * Execute a web tool call via Jina AI.
 * - web_fetch uses the Jina Reader API (r.jina.ai/http://... or https://r.jina.ai/http://...).
 * - web_search uses the Jina Search API (s.jina.ai/http://...) or the REST endpoint if an API key is present.
 * Claude Generated.
 */
ApiAbstraction.prototype._executeJinaToolCall = function(aliasId, resolved, name, args, callback) {
    var self = this;
    // Jina key comes only from the global config (Settings → Web tools). Claude Generated
    var jinaKey = resolved._jinaApiKey || "";

    if (name === 'web_fetch') {
        var url = (args && args.url) ? String(args.url) : "";
        if (!url) {
            callback("web_fetch called without a url", true, []);
            return;
        }
        var readerUrl = this._buildJinaReaderUrl(url);
        logInfo("ApiAbstraction", "Jina Reader fetch: " + readerUrl);
        this._jinaCall(readerUrl, jinaKey, function(err, text) {
            if (err) {
                callback("web_fetch failed: " + err, true, []);
                return;
            }
            if (text.length > 4000) text = text.substring(0, 4000) + "...";
            var lines = ["URL: " + url, text];
            callback(lines.join("\n"), false, [{ title: url, url: url }]);
        }, resolved._cancelToken);
        return;
    }

    if (name === 'web_search') {
        var query = (args && args.query) ? String(args.query) : "";
        if (!query) {
            callback("web_search called without a query", true, []);
            return;
        }
        if (jinaKey) {
            var maxResults = (args && typeof args.max_results === 'number') ? args.max_results : 5;
            if (maxResults < 1) maxResults = 1;
            if (maxResults > 10) maxResults = 10;
            this._jinaSearchCall(query, jinaKey, maxResults, function(err, results) {
                if (err) {
                    callback("web_search failed: " + err, true, []);
                    return;
                }
                if (!results || !results.length) {
                    callback("No web search results for query: " + query, false, []);
                    return;
                }
                var lines = ["Web search results for: " + query];
                var srcs = [];
                for (var i = 0; i < results.length; i++) {
                    var r = results[i] || {};
                    var title = r.title || r.url || "untitled";
                    lines.push("[" + (i + 1) + "] " + title);
                    if (r.url) lines.push("    URL: " + r.url);
                    if (r.content) lines.push("    " + (r.content.length > 600 ? r.content.substring(0, 600) + "..." : r.content));
                    if (r.url) srcs.push({ title: title, url: r.url });
                }
                callback(lines.join("\n"), false, srcs);
            }, resolved._cancelToken);
        } else {
            // Free Jina search via s.jina.ai. NOTE: s.jina.ai now requires an API key (returns
            // HTTP 401 without one), so without a key this path fails and the user must set a
            // Jina API key in Settings → Web tools. Correct form is s.jina.ai/<query>. Claude Generated
            var searchUrl = "https://s.jina.ai/" + encodeURIComponent(query);
            logInfo("ApiAbstraction", "Jina free search: " + searchUrl);
            this._jinaCall(searchUrl, "", function(err, text) {
                if (err) {
                    callback("web_search failed: " + err + " (Jina search needs an API key — set one in Settings → Web tools)", true, []);
                    return;
                }
                if (text.length > 4000) text = text.substring(0, 4000) + "...";
                var srcs = self._extractUrlsFromText(text);
                callback("Web search results for: " + query + "\n" + text, false, srcs);
            }, resolved._cancelToken);
        }
        return;
    }

    callback("Unknown tool: " + name, true, []);
};

/**
 * Build a Jina Reader URL for a given target URL.
 * @param {string} targetUrl - URL to read
 * @returns {string} Jina Reader URL
 */
ApiAbstraction.prototype._buildJinaReaderUrl = function(targetUrl) {
    var normalized = targetUrl.trim();
    if (normalized.indexOf("http://") !== 0 && normalized.indexOf("https://") !== 0) {
        normalized = "https://" + normalized;
    }
    // Jina Reader expects the full target URL (with scheme) appended directly:
    //   https://r.jina.ai/https://example.com
    // The old "https://r.jina.ai/http/<url>" form returns HTTP 400. Claude Generated
    return "https://r.jina.ai/" + normalized;
};

/**
 * Generic GET call to Jina AI services.
 * @param {string} url - Full Jina URL
 * @param {string} apiKey - Optional Authorization token
 * @param {function} callback - (error, text)
 */
ApiAbstraction.prototype._jinaCall = function(url, apiKey, callback, cancelTok) {
    var xhr = new XMLHttpRequest();
    _cancelTrack(cancelTok, xhr);   // stop button (optional token). Claude Generated
    xhr.open("GET", url, true);
    xhr.setRequestHeader("Accept", "text/plain");
    if (apiKey) xhr.setRequestHeader("Authorization", "Bearer " + apiKey);
    xhr.timeout = 30000;

    xhr.ontimeout = function() { if (!_isCancelled(cancelTok)) callback("timeout", ""); };
    xhr.onerror = function() { if (!_isCancelled(cancelTok)) callback("network error", ""); };
    xhr.onreadystatechange = function() {
        if (_isCancelled(cancelTok)) return;
        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (xhr.status === 200) {
                callback(null, xhr.responseText || "");
            } else {
                var msg = "HTTP " + xhr.status;
                try {
                    var err = JSON.parse(xhr.responseText);
                    if (err && err.error) msg = (typeof err.error === 'string') ? err.error : (err.error.message || msg);
                } catch (e) { /* keep msg */ }
                callback(msg, "");
            }
        }
    };
    try {
        xhr.send();
    } catch (e) {
        callback("send failed: " + e.toString(), "");
    }
};

/**
 * Jina Search via the official REST endpoint (requires API key).
 * @param {string} query
 * @param {string} apiKey
 * @param {number} maxResults
 * @param {function} callback - (error, resultsArray)
 */
ApiAbstraction.prototype._jinaSearchCall = function(query, apiKey, maxResults, callback, cancelTok) {
    // Jina Search API is GET https://s.jina.ai/<query> with a Bearer key and JSON Accept header.
    // (The previously used api.jina.ai/v1/search endpoint does not exist — returns HTTP 404.)
    // Claude Generated
    var url = "https://s.jina.ai/" + encodeURIComponent(query);
    logInfo("ApiAbstraction", "Jina Search API: GET " + url);
    var xhr = new XMLHttpRequest();
    _cancelTrack(cancelTok, xhr);   // stop button (optional token). Claude Generated
    xhr.open("GET", url, true);
    xhr.setRequestHeader("Authorization", "Bearer " + apiKey);
    xhr.setRequestHeader("Accept", "application/json");
    xhr.timeout = 30000;

    xhr.ontimeout = function() { if (!_isCancelled(cancelTok)) callback("timeout", null); };
    xhr.onerror = function() { if (!_isCancelled(cancelTok)) callback("network error", null); };
    xhr.onreadystatechange = function() {
        if (_isCancelled(cancelTok)) return;
        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (xhr.status === 200) {
                try {
                    var resp = JSON.parse(xhr.responseText);
                    var data = (resp.data || resp.results || []);
                    var out = [];
                    for (var i = 0; i < data.length && i < maxResults; i++) {
                        var d = data[i] || {};
                        out.push({
                            title: d.title || d.url || "untitled",
                            url: d.url || "",
                            content: d.content || d.description || d.snippet || ""
                        });
                    }
                    callback(null, out);
                } catch (e) {
                    callback("invalid JSON response: " + e.toString(), null);
                }
            } else {
                var msg = "HTTP " + xhr.status;
                try {
                    var err = JSON.parse(xhr.responseText);
                    if (err && err.error) msg = (typeof err.error === 'string') ? err.error : (err.error.message || msg);
                } catch (e) { /* keep msg */ }
                callback(msg, null);
            }
        }
    };
    try {
        xhr.send();
    } catch (e) {
        callback("send failed: " + e.toString(), null);
    }
};

/**
 * Extract likely URLs from a Jina free-search text block to build sources.
 * @param {string} text
 * @returns {array} Array of {title, url}
 */
ApiAbstraction.prototype._extractUrlsFromText = function(text) {
    var urls = [];
    var seen = {};
    if (!text) return urls;
    // Markdown-style links: [title](url)
    var mdRe = /\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g;
    var m;
    while ((m = mdRe.exec(text)) !== null) {
        if (!seen[m[2]]) { seen[m[2]] = true; urls.push({ title: m[1] || m[2], url: m[2] }); }
    }
    // Plain http(s) URLs
    var plainRe = /(https?:\/\/[\w\-._~:/?#\[\]@!$&'()*+,;=%]+)/g;
    while ((m = plainRe.exec(text)) !== null) {
        if (!seen[m[1]]) { seen[m[1]] = true; urls.push({ title: m[1], url: m[1] }); }
    }
    return urls;
};

/**
 * Build the tool list an alias should expose to the LLM.
 * Tools are exposed when web tools are enabled, regardless of provider type,
 * so they can be backed by Ollama Cloud or Jina AI. Claude Generated.
 * @param {object} resolved - Resolved provider object
 * @returns {array} Array of tool definitions
 */
ApiAbstraction.prototype._buildOllamaTools = function(resolved) {
    var tools = [];
    if (!resolved) return tools;
    // Only offer a tool when the session enables it AND at least one configured backend can
    // serve that capability - otherwise the model would call a tool that always fails. Claude Generated
    if (resolved._enableWebSearch && this._resolveWebToolBackends(resolved, 'web_search').length) {
        tools.push(OLLAMA_WEB_SEARCH_TOOL);
    }
    if (resolved._enableWebFetch && this._resolveWebToolBackends(resolved, 'web_fetch').length) {
        tools.push(OLLAMA_WEB_FETCH_TOOL);
    }
    // Assistant tools: folder_* (list/read/search, write only when a Nextcloud folder allows it), calendar_*. Claude Generated
    if (resolved._assistant && typeof assistantToolDefinitions === 'function') {
        tools = tools.concat(assistantToolDefinitions(resolved._assistant));
    }
    // Economy mode of a local alias: the same tools with short descriptions. Claude Generated
    if (resolved._compactTools && typeof localCompactTools === 'function') tools = localCompactTools(tools);
    return tools;
};

// --- Provider-agnostic tool calling (web_search / web_fetch agent loop) ---
// The loop keeps messages in a neutral shape and each provider family (openai-compatible,
// ollama, anthropic, gemini) has one request builder and one response parser. This decouples
// web tools from the chat provider: the tools run with whichever chat model is selected, as
// long as that model supports function calling. Claude Generated.

// Determine the tool-calling dialect from the resolved provider type. Unknown/custom types are
// treated as OpenAI-compatible (the most common case). Claude Generated
ApiAbstraction.prototype._toolDialect = function(resolved) {
    var t = (resolved && (resolved.type || resolved._type)) || '';
    if (t === 'gemini' || t === 'anthropic' || t === 'ollama') return t;
    return 'openai';
};

// --- Images in history entries (ChatPage re-sends the photo of a recent user message) --------
// A history entry or neutral message may carry `images: [{data: base64, mimeType}]` (already
// encoded and downscaled by the caller). These helpers turn such a user entry into the
// provider-native message; entries without images stay plain text. Claude Generated

// True when any entry carries at least one image. Claude Generated
function _messagesHaveImages(msgs) {
    if (!msgs || !Array.isArray(msgs)) return false;
    for (var i = 0; i < msgs.length; i++) {
        if (msgs[i] && msgs[i].images && msgs[i].images.length > 0) return true;
    }
    return false;
}

// Provider-native user message with text and images. dialect: 'openai' | 'anthropic' |
// 'gemini' | 'ollama' (same layout as generateWithImages uses for the current prompt).
// Claude Generated
function _nativeImageUserMessage(dialect, text, images) {
    var i, mime;
    text = text || "";
    images = images || [];
    if (dialect === 'gemini') {
        var parts = [];
        for (i = 0; i < images.length; i++) {
            parts.push({ inline_data: { mime_type: images[i].mimeType || "image/jpeg", data: images[i].data } });
        }
        if (text) parts.push({ text: text });
        return { role: 'user', parts: parts };
    }
    if (dialect === 'anthropic') {
        var blocks = [];
        for (i = 0; i < images.length; i++) {
            blocks.push({ type: "image", source: { type: "base64", media_type: images[i].mimeType || "image/jpeg", data: images[i].data } });
        }
        if (text) blocks.push({ type: "text", text: text });
        return { role: 'user', content: blocks };
    }
    if (dialect === 'ollama') {
        var strs = [];
        for (i = 0; i < images.length; i++) strs.push(images[i].data);
        return { role: 'user', content: text, images: strs };
    }
    var arr = [];
    if (text) arr.push({ type: "text", text: text });
    for (i = 0; i < images.length; i++) {
        mime = images[i].mimeType || "image/jpeg";
        arr.push({ type: "image_url", image_url: { url: "data:" + mime + ";base64," + images[i].data } });
    }
    return { role: 'user', content: arr };
}

// One history entry ({role: 'user'|'bot'|'assistant', message|content, images?}) as a
// provider-native message for the non-tool request paths (generate, generateWithImages).
// Returns null for a system entry under anthropic/gemini (they take the system prompt apart).
// Claude Generated
function _nativeHistoryMessage(dialect, entry) {
    var text = entry.message || entry.content || "";
    var role = (entry.role === 'bot') ? 'assistant' : entry.role;
    if (role === 'user' && entry.images && entry.images.length > 0) {
        return _nativeImageUserMessage(dialect, text, entry.images);
    }
    if (dialect === 'gemini') {
        if (role === 'system') return null;
        return { role: role === 'user' ? 'user' : 'model', parts: [{ text: text }] };
    }
    if (dialect === 'anthropic' && role === 'system') return null;
    return { role: role, content: text };
}

// A list of history entries as provider-native messages. Claude Generated
function _nativeHistoryMessages(dialect, entries) {
    var out = [];
    if (!entries || !Array.isArray(entries)) return out;
    for (var i = 0; i < entries.length; i++) {
        var nm = _nativeHistoryMessage(dialect, entries[i]);
        if (nm) out.push(nm);
    }
    return out;
}

// Recursively strip JSON-schema keys Gemini rejects (e.g. `default`) and upper-case `type`
// values to match Gemini's Schema.Type enum. Claude Generated
function _sanitizeGeminiSchema(schema) {
    if (!schema || typeof schema !== 'object') return schema;
    if (Array.isArray(schema)) return schema.map(_sanitizeGeminiSchema);
    var out = {};
    for (var k in schema) {
        if (!schema.hasOwnProperty(k)) continue;
        if (k === 'default') continue;
        if (k === 'type' && typeof schema[k] === 'string') { out[k] = schema[k].toUpperCase(); continue; }
        out[k] = _sanitizeGeminiSchema(schema[k]);
    }
    return out;
}

// Tool-call arguments as an object; text that is no JSON is kept as { _raw }, an empty text (a tool
// without parameters) is {}. Claude Generated
function _parseToolArgs(a) {
    if (a && typeof a === 'object') return a;
    if (typeof a === 'string' && a.trim()) { try { return JSON.parse(a); } catch (e) { return { _raw: a }; } }
    return {};
}

// Some models (e.g. GLM on Ollama) return message.content as an array of parts or an object
// rather than a plain string. Coerce to a string so we never stream "[object Object]". Claude Generated
function _coerceToolContent(c) {
    if (typeof c === 'string') return c;
    if (c === null || typeof c === 'undefined') return "";
    if (Array.isArray(c)) {
        var s = "";
        for (var j = 0; j < c.length; j++) {
            var p = c[j];
            if (typeof p === 'string') s += p;
            else if (p && typeof p.text === 'string') s += p.text;
            else if (p && typeof p.content === 'string') s += p.content;
        }
        return s;
    }
    if (typeof c === 'object' && typeof c.text === 'string') return c.text;
    return String(c);
}

// --- Streamed rounds of the tool loop (OpenAI-compatible SSE, Ollama NDJSON) -------------------
// One state object per request, filled from complete lines only: a line cut by the network waits
// for its rest, so no token and no piece of a tool call is lost. Also used by generate() for the
// on-device server. Anthropic and Gemini rounds are not streamed. Claude Generated

// state.events counts the provider events seen: 0 at the end means the server ignored
// stream:true and sent one plain JSON body. Claude Generated
function _newToolLoopStream(dialect) {
    return { dialect: dialect, consumed: 0, events: 0, done: false, finishReason: "", error: "",
             content: "", toolCalls: [], slots: {}, toolChars: 0, promptProgress: null,
             thinking: "", reasoningChars: 0, splitter: _newThinkSplitter() };
}

/**
 * Add the tool_calls fragments of one event to state.toolCalls ([{id, name, arguments, args}]).
 * OpenAI: id and name come first, the arguments in pieces, told apart by index. Without an index a
 * fragment without a name continues the last call. A known index with another id and a name is a
 * further call (servers that number every call 0). Ollama: each entry is a whole call.
 * Claude Generated
 */
function _accumulateToolCallDelta(state, deltas) {
    if (!Array.isArray(deltas)) return;
    var calls = state.toolCalls;
    for (var i = 0; i < deltas.length; i++) {
        var d = deltas[i] || {};
        var fn = d.function || {};
        var name = typeof fn.name === 'string' ? fn.name : "";
        var hasIndex = state.dialect !== 'ollama' && typeof d.index === 'number';
        var last = calls.length - 1;
        var pos = -1;
        if (hasIndex) {
            if (state.slots.hasOwnProperty(d.index)) pos = state.slots[d.index];
        } else if (state.dialect !== 'ollama' && last >= 0 && (!name || (d.id && d.id === calls[last].id))) {
            pos = last;
        }
        if (pos >= 0 && name && d.id && calls[pos].id && d.id !== calls[pos].id) pos = -1;
        if (pos < 0) {
            calls.push({ id: undefined, name: "", arguments: "", args: null });
            pos = calls.length - 1;
        }
        if (hasIndex) state.slots[d.index] = pos;
        var call = calls[pos];
        if (d.id && !call.id) call.id = d.id;
        if (name && call.name !== name) call.name += name;
        if (typeof fn.arguments === 'string') call.arguments += fn.arguments;
        else if (fn.arguments && typeof fn.arguments === 'object') call.args = fn.arguments;
        state.toolChars += name.length + (typeof fn.arguments === 'string' ? fn.arguments.length : 1);
    }
}

/**
 * Read complete lines of a streamed answer into the state.
 * @returns {object} { text, retract, thinking, thinkingRetract }: the new text to show, and how many
 *   characters shown earlier in this request are no longer valid (bmoe-server resends the whole text
 *   and the whole thinking with bmoe.reset when it re-reads a piece, e.g. as a tool call); the same for
 *   the thinking (fields and <think> tags). state.content holds the answer only. Claude Generated
 */
function _parseToolLoopStreamChunk(state, chunkText) {
    var out = { text: "", retract: 0, thinking: "", thinkingRetract: 0 };
    var lines = chunkText.split("\n");
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (!line) continue;
        if (state.dialect !== 'ollama') {
            if (line.indexOf("data:") !== 0) continue;   // comments (keep-alive), event names
            line = line.substring(5).trim();
            if (line === "[DONE]") { state.events++; state.done = true; continue; }
        }
        var data;
        try { data = JSON.parse(line); } catch (e) { continue; }
        if (!data || typeof data !== 'object') continue;
        state.events++;
        if (data.error) {
            state.error = typeof data.error === 'string' ? data.error : (data.error.message || JSON.stringify(data.error));
            continue;
        }
        if (data.prompt_progress) state.promptProgress = data.prompt_progress;

        var d;
        if (state.dialect === 'ollama') {
            d = data.message || {};
            if (data.done) { state.done = true; state.finishReason = data.done_reason || "stop"; }
        } else {
            var choice = data.choices && data.choices[0];
            if (!choice) continue;   // e.g. the usage event
            if (choice.finish_reason) state.finishReason = choice.finish_reason;
            d = choice.delta || choice.message || {};
        }
        if (data.bmoe && data.bmoe.reset === true) {
            out.retract += state.content.length - out.text.length;
            state.content = "";
            out.text = "";
            out.thinkingRetract += state.thinking.length - out.thinking.length;
            state.thinking = "";
            out.thinking = "";
            state.splitter = _newThinkSplitter();
        }
        _addThinking(state, out, _reasoningOf(d));
        _addContent(state, out, _coerceToolContent(d.content), false);
        _accumulateToolCallDelta(state, d.tool_calls);
    }
    return out;
}

// Claude Generated
function _addThinking(state, out, text) {
    if (!text) return;
    state.thinking += text;
    out.thinking += text;
    state.reasoningChars += text.length;
}

// A piece of the content field: answer and inline <think> spans. Claude Generated
function _addContent(state, out, text, atEnd) {
    var part = _thinkSplit(state.splitter, text, atEnd);
    _addThinking(state, out, part.thinking);
    state.content += part.text;
    out.text += part.text;
}

/**
 * Take what is new in xhr.responseText and report it. Before the end only up to the last line
 * break: the rest is an unfinished line (and possibly an unfinished UTF-8 character).
 * @param {function} emit - emit(text, kind[, count]): kind 'text', or 'retract' with a count
 * @param {function} progress - progress(kind[, info]): 'toolcall', 'thinking', 'reading'
 * @param {function} [think] - think(text[, kind, count]) as emit, for the thinking (sink.add)
 * Claude Generated
 */
function _pumpToolLoopStream(state, responseText, atEnd, emit, progress, think) {
    responseText = responseText || "";
    var end = atEnd ? responseText.length : responseText.lastIndexOf("\n") + 1;
    if (end <= state.consumed && !(atEnd && state.splitter.pending)) return;
    var toolChars = state.toolChars, reasoningChars = state.reasoningChars, reading = state.promptProgress;
    var part = _parseToolLoopStreamChunk(state, responseText.substring(state.consumed, end));
    state.consumed = end;
    if (atEnd) _addContent(state, part, "", true);   // the start of a tag that never came
    if (think && part.thinkingRetract > 0) think("", 'retract', part.thinkingRetract);
    if (think && part.thinking) think(part.thinking);
    if (part.retract > 0) emit("", 'retract', part.retract);
    if (part.text) emit(part.text, 'text');
    if (state.toolChars > toolChars) progress('toolcall');
    else if (!part.text && state.reasoningChars > reasoningChars) progress('thinking');
    else if (!part.text && state.promptProgress !== reading) progress('reading', state.promptProgress);
}

/**
 * The finished stream in the shape of _parseToolLoopResponse. truncated: the stream broke off (no
 * finish reason, no [DONE]) inside the arguments of a tool call, which must not be run.
 * Claude Generated
 */
function _toolLoopStreamResult(state) {
    var out = { content: state.content, thinking: state.thinking, toolCalls: [], truncated: false };
    var ended = state.done || !!state.finishReason;
    for (var i = 0; i < state.toolCalls.length; i++) {
        var c = state.toolCalls[i];
        if (!c.name) { if (!ended) out.truncated = true; continue; }
        if (!ended && !c.args) {
            try { JSON.parse(c.arguments); } catch (e) { out.truncated = true; }
        }
        out.toolCalls.push({ id: c.id || (state.dialect === 'ollama' ? undefined : 'call_' + i),
                             name: c.name, args: c.args || _parseToolArgs(c.arguments) });
    }
    return out;
}

// Error text of a provider body ({error: "..."} or {error: {message}}), or "". Claude Generated
function _errorTextOfBody(bodyText) {
    try {
        var err = JSON.parse(bodyText).error;
        if (!err) return "";
        return typeof err === 'string' ? err : (err.message || "");
    } catch (e) {
        return "";
    }
}

// Servers that refuse stream:true together with tools ("alias\nmodel" -> true, for the app run):
// their rounds are sent without streaming, as before. Claude Generated
var _toolStreamRefused = {};

/**
 * Build a native chat request for one tool-loop iteration.
 * @param {string} dialect - 'openai' | 'ollama' | 'anthropic' | 'gemini'
 * @param {string} model
 * @param {array} msgs - neutral messages: {role:'user'|'assistant'|'tool', content, toolCalls?, toolCallId?, name?,
 *                      images? (user only: [{data, mimeType}], a re-sent history photo)}
 * @param {array} tools - OpenAI-format tool specs ({type:'function', function:{...}})
 * @param {object} opts - { systemPrompt, temperature, maxTokens, forceNoTools, stream (openai and ollama only) }
 * @returns {object} provider-native request body
 */
ApiAbstraction.prototype._buildToolLoopRequest = function(dialect, model, msgs, tools, opts) {
    opts = opts || {};
    var temp = (typeof opts.temperature === 'number') ? opts.temperature : 0.7;
    var maxTokens = opts.maxTokens || 2048;
    var sys = opts.systemPrompt || "";
    var hasTools = tools && tools.length > 0;
    var force = !!opts.forceNoTools;
    var i, m, t, tc;

    if (dialect === 'gemini') {
        var contents = [];
        for (i = 0; i < msgs.length; i++) {
            m = msgs[i];
            if (m.role === 'system') continue;
            if (m.role === 'tool') {
                // Coalesce a run of tool results into one user turn (roles must alternate).
                var gfr = [];
                while (i < msgs.length && msgs[i].role === 'tool') {
                    gfr.push({ functionResponse: { name: msgs[i].name || 'tool', response: { result: msgs[i].content || "" } } });
                    i++;
                }
                i--;
                contents.push({ role: 'user', parts: gfr });
            } else if ((m.role === 'assistant' || m.role === 'bot')) {
                var gparts = [];
                if (m.content) gparts.push({ text: m.content });
                if (m.toolCalls) for (t = 0; t < m.toolCalls.length; t++) gparts.push({ functionCall: { name: m.toolCalls[t].name, args: m.toolCalls[t].args || {} } });
                if (!gparts.length) gparts.push({ text: "" });
                contents.push({ role: 'model', parts: gparts });
            } else if (m.images && m.images.length > 0) {
                contents.push(_nativeImageUserMessage('gemini', m.content, m.images));   // history photo, Claude Generated
            } else {
                contents.push({ role: 'user', parts: [{ text: m.content || "" }] });
            }
        }
        var greq = { contents: contents, generationConfig: { temperature: temp, maxOutputTokens: maxTokens } };
        if (sys) greq.systemInstruction = { parts: [{ text: sys }] };
        if (hasTools) {
            greq.tools = [{ function_declarations: tools.map(function(x) {
                return { name: x.function.name, description: x.function.description, parameters: _sanitizeGeminiSchema(x.function.parameters) };
            }) }];
            greq.tool_config = { function_calling_config: { mode: force ? 'NONE' : 'AUTO' } };
        }
        return greq;
    }

    if (dialect === 'anthropic') {
        var amsgs = [];
        for (i = 0; i < msgs.length; i++) {
            m = msgs[i];
            if (m.role === 'system') continue;
            if (m.role === 'tool') {
                // Coalesce a run of tool results into one user turn (roles must alternate).
                var atr = [];
                while (i < msgs.length && msgs[i].role === 'tool') {
                    atr.push({ type: 'tool_result', tool_use_id: msgs[i].toolCallId || "", content: msgs[i].content || "" });
                    i++;
                }
                i--;
                amsgs.push({ role: 'user', content: atr });
            } else if ((m.role === 'assistant' || m.role === 'bot')) {
                var ablocks = [];
                if (m.content) ablocks.push({ type: 'text', text: m.content });
                if (m.toolCalls) for (t = 0; t < m.toolCalls.length; t++) { tc = m.toolCalls[t]; ablocks.push({ type: 'tool_use', id: tc.id || ('call_' + t), name: tc.name, input: tc.args || {} }); }
                if (!ablocks.length) ablocks.push({ type: 'text', text: "" });
                amsgs.push({ role: 'assistant', content: ablocks });
            } else if (m.images && m.images.length > 0) {
                amsgs.push(_nativeImageUserMessage('anthropic', m.content, m.images));   // history photo, Claude Generated
            } else {
                amsgs.push({ role: 'user', content: m.content || "" });
            }
        }
        var areq = { model: model, messages: amsgs, max_tokens: maxTokens, temperature: temp };
        if (sys) areq.system = sys;
        if (hasTools) {
            areq.tools = tools.map(function(x) {
                return { name: x.function.name, description: x.function.description, input_schema: x.function.parameters };
            });
            if (force) areq.tool_choice = { type: 'none' };
        }
        return areq;
    }

    if (dialect === 'ollama') {
        var omsgs = [];
        if (sys) omsgs.push({ role: 'system', content: sys });
        for (i = 0; i < msgs.length; i++) {
            m = msgs[i];
            if (m.role === 'system') continue;
            if ((m.role === 'assistant' || m.role === 'bot')) {
                var oam = { role: 'assistant', content: m.content || "" };
                if (m.toolCalls && m.toolCalls.length) oam.tool_calls = m.toolCalls.map(function(x) { return { function: { name: x.name, arguments: x.args || {} } }; });
                omsgs.push(oam);
            } else if (m.role === 'tool') {
                omsgs.push({ role: 'tool', content: m.content || "", tool_name: m.name || "" });
            } else if (m.role === 'user' && m.images && m.images.length > 0) {
                omsgs.push(_nativeImageUserMessage('ollama', m.content, m.images));   // history photo, Claude Generated
            } else {
                omsgs.push({ role: m.role, content: m.content || "" });
            }
        }
        var oreq = { model: model, messages: omsgs, stream: !!opts.stream };
        // Ollama has no tool_choice; withholding the tools forces a textual answer.
        if (hasTools && !force) oreq.tools = tools;
        return oreq;
    }

    // OpenAI-compatible (default)
    var msgsOut = [];
    if (sys) msgsOut.push({ role: 'system', content: sys });
    for (i = 0; i < msgs.length; i++) {
        m = msgs[i];
        if (m.role === 'system') continue;
        if ((m.role === 'assistant' || m.role === 'bot')) {
            var oaam = { role: 'assistant', content: m.content || "" };
            if (m.toolCalls && m.toolCalls.length) oaam.tool_calls = m.toolCalls.map(function(x, idx) {
                return { id: x.id || ('call_' + idx), type: 'function', function: { name: x.name, arguments: JSON.stringify(x.args || {}) } };
            });
            msgsOut.push(oaam);
        } else if (m.role === 'tool') {
            msgsOut.push({ role: 'tool', tool_call_id: m.toolCallId || "", content: m.content || "" });
        } else if (m.role === 'user' && m.images && m.images.length > 0) {
            msgsOut.push(_nativeImageUserMessage('openai', m.content, m.images));   // history photo, Claude Generated
        } else {
            msgsOut.push({ role: m.role, content: m.content || "" });
        }
    }
    var oareq = { model: model, messages: msgsOut, temperature: temp, max_tokens: maxTokens, stream: !!opts.stream };
    if (hasTools) { oareq.tools = tools; oareq.tool_choice = force ? 'none' : 'auto'; }
    return oareq;
};

/**
 * Parse a provider-native chat response into a neutral shape.
 * @returns {object|null} { content: string, toolCalls: [{id, name, args}], thinking: string } or null if the
 *                        response is malformed for openai/ollama (missing message).
 */
ApiAbstraction.prototype._parseToolLoopResponse = function(dialect, response) {
    var content = "";
    var toolCalls = [];
    var i;

    if (dialect === 'gemini') {
        var cand = response && response.candidates && response.candidates[0];
        var parts = (cand && cand.content && cand.content.parts) ? cand.content.parts : [];
        for (i = 0; i < parts.length; i++) {
            if (parts[i].text) content += parts[i].text;
            if (parts[i].functionCall) toolCalls.push({ id: undefined, name: parts[i].functionCall.name, args: parts[i].functionCall.args || {} });
        }
        return { content: content, toolCalls: toolCalls };
    }

    if (dialect === 'anthropic') {
        var blocks = (response && response.content) ? response.content : [];
        for (i = 0; i < blocks.length; i++) {
            if (blocks[i].type === 'text') content += blocks[i].text || "";
            else if (blocks[i].type === 'tool_use') toolCalls.push({ id: blocks[i].id, name: blocks[i].name, args: blocks[i].input || {} });
        }
        return { content: content, toolCalls: toolCalls, thinking: _anthropicThinking(response) };
    }

    var msg = (dialect === 'ollama')
        ? (response && response.message)
        : (response && response.choices && response.choices[0] && response.choices[0].message);
    if (!msg) return null;
    var split = _thinkSplit(_newThinkSplitter(), _coerceToolContent(msg.content), true);
    var field = _reasoningOf(msg);
    var tcs = msg.tool_calls || [];
    for (i = 0; i < tcs.length; i++) {
        var fn = tcs[i].function || {};
        toolCalls.push({ id: tcs[i].id, name: fn.name, args: _parseToolArgs(fn.arguments) });
    }
    return { content: split.text, toolCalls: toolCalls,
             thinking: field + (field && split.thinking ? "\n\n" : "") + split.thinking };
};

/**
 * Agent loop for the web and assistant tools. With a streamCallback each iteration of an
 * OpenAI-compatible or Ollama model is streamed (text as it arrives, tool calls collected until
 * the end of the round); Anthropic and Gemini iterations answer in one piece. A live "search log"
 * shows the tool calls, the sources used are collected and a localized "Sources" block is
 * appended to the answer. On the final allowed iteration
 * the tools are withheld, forcing the model to produce a textual answer instead of looping
 * forever - this replaces the previous "tool loop exceeded" error. Claude Generated.
 *
 * @param {string} aliasId - Alias identifier
 * @param {object} resolved - Resolved provider
 * @param {string} model - Model name
 * @param {array} messages - Conversation messages
 * @param {function} callback - Final success callback (text, thinking of all rounds)
 * @param {function} errorCallback - Error callback
 * @param {function} [streamCallback] - (text, kind[, count]) incremental text; kind 'text' (written by the
 *   model), 'log' (tool lines, sources, separators) or 'retract' (drop the last `count` characters)
 * @param {object} [options] - { toolLabels: {searching, reading, sourcesHeader}, maxToolIterations,
 *   progressCallback(kind[, info]) } kinds: 'request' (a round is sent), 'reading' (info: prompt progress of
 *   the server), 'thinking', 'toolcall' (the model writes a call), 'tool' (tools run);
 *   thinkingCallback(text[, kind, count]) see _newThinkingSink. The thinking is not part of later rounds.
 */
ApiAbstraction.prototype._generateWithTools = function(aliasId, resolved, model, messages, callback, errorCallback, streamCallback, options) {
    var self = this;
    var dialect = this._toolDialect(resolved);
    var tools = this._buildOllamaTools(resolved);
    if (!tools.length) {
        // Should not happen - generate() only routes here when tools exist
        errorCallback && errorCallback("No tools enabled for alias " + aliasId);
        return;
    }

    options = options || {};
    var labels = options.toolLabels || {};
    var labelSearching = labels.searching || "Searching the web: %1";
    var labelReading = labels.reading || "Reading page: %1";
    var labelSources = labels.sourcesHeader || "Sources";
    // Stop button: no new request, tool call or callback once the token is cancelled. Claude Generated
    var cancelTok = resolved._cancelToken || null;

    var apiKey = resolved._apiKey;
    var maxIterations = (typeof options.maxToolIterations === 'number' && options.maxToolIterations > 0)
                        ? Math.floor(options.maxToolIterations) : 8;
    // Opt-in: deterministically fetch URLs the user pasted (off by default - many models
    // already call web_fetch themselves, and not everyone wants automatic fetching). Claude Generated
    var autoFetchUrls = !!options.autoFetchUrls;
    var iteration = 0;

    // Collected sources (deduplicated by URL) for the final "Sources" block
    var sources = [];
    var seenUrls = {};
    // URLs already auto-fetched (user-pasted prefetch + top search results), to avoid re-fetching
    var fetchedUrls = {};
    function addSources(list) {
        if (!list) return;
        for (var i = 0; i < list.length; i++) {
            var s = list[i];
            if (s && s.url && !seenUrls[s.url]) { seenUrls[s.url] = true; sources.push(s); }
        }
    }

    // Unified output sink: stream when possible, otherwise buffer for the non-streaming callback
    var streamedAnything = false;
    var nonStreamBuffer = "";
    // kind: see streamCallback above. Claude Generated
    function emit(text, kind, count) {
        if (!text && kind !== 'retract') return;
        if (streamCallback) {
            try { streamCallback(text, kind || 'log', count); } catch (e) { logError("ApiAbstraction", "streamCallback error: " + e); }
        } else {
            nonStreamBuffer += text;
        }
        streamedAnything = true;
    }

    function progress(kind, info) {
        if (!options.progressCallback || _isCancelled(cancelTok)) return;
        try { options.progressCallback(kind, info); } catch (e) { logError("ApiAbstraction", "progressCallback error: " + e); }
    }

    var sink = _newThinkingSink(options, cancelTok);   // the thinking of all rounds. Claude Generated

    // Streamed rounds: see _newToolLoopStream. Claude Generated
    var streamKey = aliasId + "\n" + model;
    var canStream = !!streamCallback && (dialect === 'openai' || dialect === 'ollama') && supportsStreaming(resolved);

    // The mutable messages array we'll keep appending to
    var workingMessages = [];
    for (var m = 0; m < messages.length; m++) {
        var src = messages[m];
        var wm = { role: src.role, content: src.message || src.content };
        // A re-sent history photo stays on its user message (_buildToolLoopRequest). Claude Generated
        if (src.images && src.images.length > 0) wm.images = src.images;
        workingMessages.push(wm);
    }

    // shown: the answer was already streamed. Claude Generated
    function finish(finalContent, shown) {
        if (!shown && finalContent) {
            if (streamedAnything) emit("\n");
            emit(finalContent, 'text');
        }
        if (sources.length) {
            var block = "\n\n―――――――――\n" + labelSources + ":\n";
            for (var i = 0; i < sources.length; i++) {
                block += (i + 1) + ". " + sources[i].title + " — " + sources[i].url + "\n";
            }
            emit(block);
        }
        if (streamCallback) {
            callback && callback("", sink.text);
        } else {
            callback && callback(nonStreamBuffer, sink.text);
        }
    }

    var finalNudged = false;
    var FINAL_ANSWER_NUDGE = "Do not call any more tools. Write your final answer now, in the language of my question, "
                           + "using only what you have gathered so far. If it is not enough, say what is missing.";
    var NO_FINAL_ANSWER_ERROR = "The model kept calling tools and wrote no answer. Ask again, perhaps with a narrower question.";

    function runIteration() {
        if (_isCancelled(cancelTok)) {
            logInfo("ApiAbstraction", "Tool loop stopped before iteration " + (iteration + 1) + " (cancelled)");
            return;
        }
        iteration++;
        // On the final allowed iteration we force the model to answer instead of calling more
        // tools. We keep the tool definitions in the request (Anthropic/Gemini reject tool_use
        // history without a tools field) but set tool_choice/mode to "none". Claude Generated
        var isLastIteration = (iteration >= maxIterations);

        var url = buildEndpointUrl(resolved, 'chat', { model: model }, { apiKey: apiKey });
        if (!url) {
            errorCallback && errorCallback("Failed to build URL");
            return;
        }
        var headers = buildHeaders(resolved, apiKey);
        // Provider-agnostic request: native tool schema + native message threading. Claude Generated
        var requestData = _applyLocalOptions(self._buildToolLoopRequest(dialect, model, workingMessages, tools, {
            systemPrompt: options.systemPrompt,
            temperature: 0.7,
            maxTokens: 2048,
            forceNoTools: isLastIteration,
            stream: canStream && !_toolStreamRefused[streamKey]
        }), resolved);
        var stream = requestData.stream === true ? _newToolLoopStream(dialect) : null;
        // bmoe-server (as llama-server) then reports how much of the prompt is read. Claude Generated
        if (stream && resolved.type === LOCAL_TYPE) {
            requestData.return_progress = true;
            if (cancelTok) cancelTok.localStream = { state: stream, url: resolved.base_url };
        }

        logInfo("ApiAbstraction", "Web tool loop (" + dialect + ") iteration " + iteration + "/" + maxIterations
                + (isLastIteration ? " (final, tools forced off)" : "") + (stream ? ", streamed" : ", not streamed"));
        logVerbose("ApiAbstraction", "Web tool loop body: " + JSON.stringify(requestData).substring(0, 500));

        var xhr = new XMLHttpRequest();
        _cancelTrack(cancelTok, xhr);
        xhr.open("POST", url, true);
        for (var hn in headers) {
            if (headers.hasOwnProperty(hn)) xhr.setRequestHeader(hn, headers[hn]);
        }
        xhr.timeout = resolved._timeout * 3;

        // One outcome per round, whichever event comes first. Claude Generated
        var settled = false;
        var textShown = false;   // text of this round is already in the bubble
        function fail(message) {
            if (settled || _isCancelled(cancelTok)) return;
            settled = true;
            // A server that does not know the thinking fields: the same round again without them. Claude Generated
            if (!textShown && _localFieldRefusedBy(message, requestData, resolved)) {
                iteration--;
                runIteration();
                return;
            }
            // A server that cannot stream with tools: the same round again without streaming
            if (stream && !textShown && /\bstream(ing|ed)?\b/i.test(message)) {
                logNormal("ApiAbstraction", "Streaming with tools refused (" + String(message).substring(0, 120) + "): asking again without streaming");
                _toolStreamRefused[streamKey] = true;
                iteration--;
                runIteration();
                return;
            }
            errorCallback && errorCallback("Web tool loop: " + message);
        }
        function onStreamed(text, kind, count) {
            if (kind === 'text' && !textShown) {
                textShown = true;
                if (streamedAnything) emit("\n");
            }
            emit(text, kind, count);
        }

        xhr.ontimeout = function() { fail("request timeout (iteration " + iteration + ")"); };
        xhr.onerror = function() { fail("network error (iteration " + iteration + ")"); };
        xhr.onreadystatechange = function() {
            if (_isCancelled(cancelTok) || settled) return;
            if (stream && xhr.readyState === XMLHttpRequest.LOADING && xhr.status === 200) {
                _pumpToolLoopStream(stream, xhr.responseText, false, onStreamed, progress, sink.add);
                return;
            }
            if (xhr.readyState !== XMLHttpRequest.DONE) return;

            if (xhr.status !== 200) {
                fail(_errorTextOfBody(xhr.responseText) || ("HTTP " + xhr.status));
                return;
            }

            var parsed = null;
            var finishReason = "";
            if (stream) {
                _pumpToolLoopStream(stream, xhr.responseText, true, onStreamed, progress, sink.add);
                if (_isCancelled(cancelTok)) return;
                if (stream.error) { fail(stream.error); return; }
            }
            if (stream && stream.events > 0) {
                parsed = _toolLoopStreamResult(stream);
                finishReason = stream.finishReason;
                if (parsed.truncated) { fail("the answer broke off inside a tool call"); return; }
                logInfo("ApiAbstraction", "Streamed round ended: " + (stream.finishReason || (stream.done ? "[DONE]" : "no end mark"))
                        + ", " + parsed.content.length + " characters, " + parsed.toolCalls.length + " tool call(s)");
            } else {
                var response;
                try {
                    response = JSON.parse(xhr.responseText);
                } catch (e) {
                    fail("invalid JSON response");
                    return;
                }
                parsed = self._parseToolLoopResponse(dialect, response);
                if (!parsed) {
                    fail(_errorTextOfBody(xhr.responseText) || "response missing message");
                    return;
                }
                sink.add(parsed.thinking);
                finishReason = _finishReasonOf(response);
            }
            settled = true;

            var toolCalls = parsed.toolCalls || [];
            // The on-device server: the whole answer limit went into thinking. Claude Generated
            if (resolved._localOptions && !toolCalls.length && thinkingUsedAnswerLimit(finishReason, parsed.content, parsed.thinking)) {
                errorCallback && errorCallback(THINKING_LIMIT_ERROR);
                return;
            }
            // Append the assistant's reply (neutral form; may include content and/or tool calls)
            workingMessages.push({
                role: "assistant",
                content: parsed.content || "",
                toolCalls: toolCalls.length ? toolCalls : undefined
            });

            var willCallTools = toolCalls.length > 0 && !isLastIteration;

            if (willCallTools) {
                // Any commentary the model produced alongside its tool calls stays in the bubble;
                // the tool lines start on a line of their own
                if (parsed.content && !textShown) emit(parsed.content, 'text');
                if (parsed.content || textShown) emit("\n");
                progress('tool');
                executeToolCallsSequentially(toolCalls, 0, function(err) {
                    if (err) {
                        errorCallback && errorCallback("Web tool: " + err);
                        return;
                    }
                    runIteration();
                });
                return;
            }

            // The final round (tools forced off) still came back with a tool call and no text: some models
            // (observed: deepseek via Ollama after a long research) ignore "no tools" and the answer stayed
            // EMPTY, only the tool lines were shown. Ask once, without tools, for the answer from what has
            // been gathered; if there is still no text, say so instead of showing nothing. Claude Generated
            if (isLastIteration && toolCalls.length > 0 && !String(parsed.content || "").replace(/\s+/g, "") && !textShown) {
                if (!finalNudged) {
                    finalNudged = true;
                    logInfo("ApiAbstraction", "Final round returned a tool call and no text: asking once for the answer");
                    workingMessages.pop();   // the unusable reply with the tool call
                    workingMessages.push({ role: "user", content: FINAL_ANSWER_NUDGE });
                    runIteration();
                    return;
                }
                errorCallback && errorCallback(NO_FINAL_ANSWER_ERROR);
                return;
            }

            // No (further) tool calls - this is the final answer
            finish(parsed.content || "", textShown);
        };
        progress('request');
        sink.nextPart();
        try {
            xhr.send(JSON.stringify(requestData));
        } catch (e) {
            fail("send failed: " + e.toString());
        }
    }

    // Emit a live "search log" line so the user sees the tool calls.
    // The function form of replace() avoids '$' in the value being treated as a backreference.
    // Identical lines are shown only once - models often repeat the same query/url across
    // iterations and we do not want to spam the bubble with duplicates. Claude Generated.
    var loggedLines = {};
    function fmt(template, value) {
        return template.replace("%1", function() { return value; });
    }
    function logToolStart(name, args) {
        var line;
        if (name === 'web_search') {
            var q = (args && args.query) ? String(args.query) : "";
            line = fmt(labelSearching, '"' + q + '"');
        } else if (name === 'web_fetch') {
            var u = (args && args.url) ? String(args.url) : "";
            line = fmt(labelReading, u);
        } else if (typeof isAssistantTool === 'function' && isAssistantTool(name)) {
            // Assistant access, one translated line per source, e.g. "🔧 Calendar: events 2026-12-21"
            // (templates from the caller, labels.tools; format in Compaction.js compactToolLine).
            // Stored messages of earlier versions used "📁 events 2026-12-21". Claude Generated
            if (typeof compactToolLine === 'function') {
                line = compactToolLine(labels.tools || {}, name, args);
            } else {
                line = "🔧 " + name;
            }
        } else {
            return;
        }
        // A write is shown every time, also a repeated one (e.g. the retry with overwrite=true),
        // so no write to the user's files goes unseen. Claude Generated
        if (loggedLines[line] && name !== 'folder_write') return;
        loggedLines[line] = true;
        emit(line + "\n");
    }

    function executeToolCallsSequentially(calls, idx, done) {
        if (idx >= calls.length) {
            done(null);
            return;
        }
        // Neutral tool call shape produced by _parseToolLoopResponse: { id, name, args }
        var call = calls[idx] || {};
        var name = call.name || "";
        var args = call.args || {};

        logInfo("ApiAbstraction", "Web tool call: " + name + " args=" + JSON.stringify(args).substring(0, 200));
        logToolStart(name, args);

        self.executeToolCall(aliasId, resolved, name, args, function(result, isError, resultSources) {
            if (_isCancelled(cancelTok)) {
                // Stopped while the tool ran (e.g. a Nextcloud or mail call that cannot be aborted)
                logInfo("ApiAbstraction", "Tool result " + name + " discarded (cancelled)");
                return;
            }
            // Diagnostic trace: outcome and size only; error texts are short and carry no secrets
            logInfo("ApiAbstraction", "Tool result " + name + ": " + (isError ? "ERROR " + String(result).substring(0, 160)
                    : "ok, " + String(result || "").length + " chars"));
            // Append the tool result as a neutral tool message; _buildToolLoopRequest converts it
            // to each provider's native form (tool_name / tool_call_id / functionResponse). Claude Generated
            var toolMsg = {
                role: "tool",
                content: result || "",
                name: name,
                toolCallId: call.id
            };
            workingMessages.push(toolMsg);
            if (!isError) {
                addSources(resultSources);
            } else {
                logError("ApiAbstraction", "Web tool " + name + " returned error: " + result);
                // Continue the loop even on tool error so the LLM can react
            }

            // Opt-in: after a web_search, automatically read the top result pages in full and
            // append their content to this same tool message (so there is no orphan tool reply).
            if (!isError && autoFetchUrls && name === 'web_search' && resultSources && resultSources.length) {
                autoReadTopResults(resultSources, toolMsg, function() {
                    executeToolCallsSequentially(calls, idx + 1, done);
                });
                return;
            }

            executeToolCallsSequentially(calls, idx + 1, done);
        });
    }

    // --- Deterministic auto web_fetch (opt-in) ---
    // When the user enabled "auto-fetch URLs" AND web_fetch is enabled, we (a) fetch any http(s)
    // URL in the latest user message before the model runs, and (b) read the top result pages of
    // each web_search in full. Both inject page content the model can use and add to Sources.
    // Disabled by default - capable models call web_fetch themselves. Claude Generated.
    function extractUrls(text) {
        if (!text) return [];
        var re = /https?:\/\/[^\s<>"')]+/g;
        var out = [], seen = {}, mt;
        while ((mt = re.exec(text)) !== null) {
            var u = mt[0].replace(/[.,;:!?)\]}'"]+$/, "");  // drop trailing punctuation
            if (u && !seen[u]) { seen[u] = true; out.push(u); }
        }
        return out;
    }

    // Fetch a single URL once (deduped via fetchedUrls), showing the live "reading" log line.
    // Calls back with the page text on success, or null on error / skip.
    function doWebFetch(url, cb) {
        if (!url || fetchedUrls[url]) { cb(null); return; }
        fetchedUrls[url] = true;
        logToolStart('web_fetch', { url: url });
        self.executeToolCall(aliasId, resolved, 'web_fetch', { url: url }, function(result, isError, resultSources) {
            if (_isCancelled(cancelTok)) return;   // stopped: the loop ends here. Claude Generated
            if (!isError) {
                addSources(resultSources);
                cb(result || "");
            } else {
                logError("ApiAbstraction", "Auto web_fetch failed for " + url + ": " + result);
                cb(null);
            }
        });
    }

    // Read the top result pages of a web_search in full and append them to its tool message,
    // so there is no orphan tool reply (the API expects one tool message per model tool_call).
    function autoReadTopResults(resultSources, toolMsg, done) {
        var topN = 2;
        var urls = [];
        for (var i = 0; i < resultSources.length && urls.length < topN; i++) {
            var u = resultSources[i] && resultSources[i].url;
            if (u && !fetchedUrls[u]) urls.push(u);
        }
        if (!urls.length) { done(); return; }
        var k = 0;
        function nextTop() {
            if (k >= urls.length) { done(); return; }
            var url = urls[k++];
            doWebFetch(url, function(text) {
                if (text) toolMsg.content += "\n\n[Full page " + url + "]\n" + text;
                nextTop();
            });
        }
        nextTop();
    }

    // Auto-fetch the URLs the user pasted into their latest message (injected as context).
    function prefetchUserUrls(doneFetching) {
        if (!autoFetchUrls || !resolved._enableWebFetch) { doneFetching(); return; }

        var lastUserIdx = -1;
        for (var i = workingMessages.length - 1; i >= 0; i--) {
            if (workingMessages[i].role === 'user') { lastUserIdx = i; break; }
        }
        if (lastUserIdx === -1) { doneFetching(); return; }

        var urls = extractUrls(workingMessages[lastUserIdx].content);
        if (!urls.length) { doneFetching(); return; }
        var maxFetch = 3;
        if (urls.length > maxFetch) urls = urls.slice(0, maxFetch);

        logInfo("ApiAbstraction", "Auto web_fetch: " + urls.length + " URL(s) from user message");

        var fi = 0;
        function nextUrl() {
            if (fi >= urls.length) { doneFetching(); return; }
            var url = urls[fi++];
            doWebFetch(url, function(text) {
                if (text) {
                    // model-facing only (not shown in the chat bubble), so no qsTr needed
                    workingMessages[lastUserIdx].content += "\n\n[Auto-fetched page " + url + "]\n" + text;
                }
                nextUrl();
            });
        }
        nextUrl();
    }

    prefetchUserUrls(function() { runIteration(); });
};