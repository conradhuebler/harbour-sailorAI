// LLM API — QML facade for the API abstraction layer
// Single entry point for all QML code: holds the ApiAbstraction singleton and the
// embedded provider configuration, plus QML-specific helpers (image encoding,
// per-session web-tool override, Ollama account check).
// Claude Generated - Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>

.pragma library

// Include dependencies (all in same directory)
Qt.include("DebugLogger.js")
Qt.include("ConfigLoader.js")
Qt.include("EndpointBuilder.js")
Qt.include("AliasManager.js")
Qt.include("ApiAbstraction.js")
Qt.include("FolderTools.js")
Qt.include("CalendarTools.js")
Qt.include("Proposals.js")     // proposal cards (calendar events), after CalendarTools.js; Claude Generated
Qt.include("MailTools.js")
Qt.include("ChatTools.js")
Qt.include("MemoryTools.js")
Qt.include("MemorySelect.js")  // which notes go into a request, memory_search scoring; Claude Generated
Qt.include("MemoryAudit.js")   // the note audit: request, chunks, cost, answer parser; Claude Generated
Qt.include("TodoTools.js")   // to-do tools of the assistant, Claude Generated
Qt.include("Compaction.js")
Qt.include("LocalModel.js")    // on-device server: economy mode, time limits, systemd errors; Claude Generated

// Embedded API configuration (avoids XHR on qrc://)
var _apiConfig = {
    "api_endpoints": {
        "openai": {
            "name": "OpenAI Compatible",
            "type": "openai",
            "description": "OpenAI API (GPT-4o, GPT-4o-mini, o3, …)",
            "signupUrl": "https://platform.openai.com/",
            "base_url": "https://api.openai.com/v1",
            "endpoints": {
                "chat": "/chat/completions",
                "models": "/models",
                "streaming": "/chat/completions"
            },
            "authentication": {
                "header": "Authorization",
                "prefix": "Bearer "
            },
            "features": {
                "supportsStreaming": true,
                "supportsImages": true,
                "supportsThinking": false
            },
            "defaultModels": [],
            "headers": {
                "required": ["Content-Type", "Authorization"],
                "optional": {}
            }
        },
        "anthropic": {
            "name": "Anthropic Claude",
            "type": "anthropic",
            "description": "Anthropic Claude API (Claude 3.5/4 Sonnet, Opus, Haiku, …)",
            "signupUrl": "https://platform.claude.com/",
            "base_url": "https://api.anthropic.com/v1",
            "endpoints": {
                "chat": "/messages",
                "models": "/models",
                "streaming": "/messages"
            },
            "authentication": {
                "header": "x-api-key",
                "prefix": ""
            },
            "features": {
                "supportsStreaming": true,
                "supportsImages": true,
                "supportsThinking": true
            },
            "defaultModels": [],
            "headers": {
                "required": ["Content-Type", "x-api-key"],
                "optional": {
                    "anthropic-version": "2023-06-01"
                }
            }
        },
        "gemini": {
            "name": "Google Gemini",
            "type": "gemini",
            "description": "Google Gemini API (Gemini 1.5/2.0 Pro/Flash, …)",
            "signupUrl": "https://aistudio.google.com/app/apikey",
            "base_url": "https://generativelanguage.googleapis.com/v1beta/models",
            "endpoints": {
                "chat": "{model}:generateContent",
                "models": "",
                "streaming": "{model}:streamGenerateContent"
            },
            "authentication": {
                "header": "x-goog-api-key",
                "prefix": "",
                "urlParam": "key"
            },
            "features": {
                "supportsStreaming": true,
                "supportsImages": true,
                "supportsThinking": true
            },
            "defaultModels": [],
            "headers": {
                "required": ["Content-Type", "x-goog-api-key"],
                "optional": {}
            }
        },
        "ollama": {
            "name": "Ollama",
            "type": "ollama",
            "description": "Ollama local server or ollama.com remote endpoint",
            "signupUrl": "https://ollama.com/signup",
            "base_url": "https://ollama.com",
            "endpoints": {
                "chat": "/api/chat",
                "models": "/api/tags",
                "streaming": "/api/chat"
            },
            "authentication": {
                "header": "Authorization",
                "prefix": "Bearer "
            },
            "features": {
                "supportsStreaming": true,
                "supportsImages": true,
                "supportsThinking": false
            },
            "defaultModels": [],
            "headers": {
                "required": ["Content-Type"],
                "optional": {}
            }
        },
        // bmoe-server on the phone itself (docs/LOCAL_MODEL.md): OpenAI-compatible, no key and so no
        // authentication header (requiredApiKey false), text only. Claude Generated
        "local": {
            "name": "On this device",
            "type": "local",
            "description": "Local model server on this device (bmoe-server)",
            "signupUrl": "",
            "base_url": LOCAL_URL,
            "requiredApiKey": false,
            "endpoints": {
                "chat": "/chat/completions",
                "models": "/models",
                "streaming": "/chat/completions"
            },
            "authentication": {
                "header": "Authorization",
                "prefix": "Bearer "
            },
            "features": {
                "supportsStreaming": true,
                "supportsImages": false,
                "supportsThinking": false
            },
            "defaultModels": [],
            "headers": {
                "required": ["Content-Type"],
                "optional": {}
            }
        }
    }
};

// Singleton API instance
var _api = new ApiAbstraction(_apiConfig);

// --- Provider type info ---

// Map of provider type id → native provider template (name, description, signupUrl,
// base_url, features, ...) straight from the embedded config. Claude Generated
function getProviderTypes() {
    var types = {};
    var ids = _api.getProviderIds();
    for (var i = 0; i < ids.length; i++) {
        var p = _api.getProvider(ids[i]);
        if (p) types[ids[i]] = p;
    }
    return types;
}

// Whether the alias's provider type supports streaming responses. Claude Generated
function aliasSupportsStreaming(aliasId) {
    var alias = _api.getAlias(aliasId);
    var provider = alias ? _api.getProvider(alias.type) : null;
    return !!(provider && provider.features && provider.features.supportsStreaming);
}

// --- Alias CRUD ---

// contextWindow (optional, Claude Generated): tokens, 0/absent = Automatic
function addProviderAlias(aliasId, name, type, url, apiKey, port, description, timeout, favoriteModel, enableThinking, contextWindow) {
    return _api.addAlias(aliasId, name, type, url, apiKey, port, description, timeout, favoriteModel, enableThinking, contextWindow);
}

function removeProviderAlias(aliasId) {
    return _api.removeAlias(aliasId);
}

function getProviderAliases() {
    return _api.getAliasIds();
}

function getProviderAlias(aliasId) {
    return _api.getAlias(aliasId);
}

// contextWindow (optional, Claude Generated): tokens, 0 = Automatic, undefined = unchanged
function updateProviderAlias(aliasId, name, url, apiKey, description, timeout, favoriteModel, enableThinking, contextWindow) {
    return _api.updateAlias(aliasId, name, url, apiKey, description, timeout, favoriteModel, enableThinking, contextWindow);
}

// --- Availability ---

// Claude Generated: how long the app waits for an extra request of its own (summary, note selection,
// note audit, mail rating) with this alias: baseMs, or for a local alias as long as a generation.
function requestTimeoutMs(aliasId, baseMs) {
    var alias = _api.getAlias(aliasId);
    return localRequestTimeoutMs(alias ? alias.type : "", alias ? alias.timeout : 0, baseMs);
}

function getAliasAvailability(aliasId) {
    return _api.getAvailability(aliasId);
}

function checkAliasAvailability(aliasId, callback) {
    return _api.checkAvailability(aliasId, callback);
}

// Claude Generated: Verify an Ollama.com account via POST /api/me.
// Returns {success: bool, account: {...} | null, error: string | null} to the callback.
function checkOllamaAccount(url, apiKey, callback) {
    if (!url || url.trim() === "") {
        callback(false, null, "URL missing");
        return;
    }
    if (!apiKey || apiKey.trim() === "") {
        callback(false, null, "API key missing");
        return;
    }

    var baseUrl = url;
    if (baseUrl.indexOf("http://") !== 0 && baseUrl.indexOf("https://") !== 0) {
        baseUrl = "https://" + baseUrl;
    }
    // Drop trailing /v1 or /api path segments so /api/me is always reached at host level.
    baseUrl = baseUrl.replace(/\/*(?:api\/?)?$/, "").replace(/\/*v1\/?$/, "");
    var endpoint = baseUrl + "/api/me";

    logVerbose("LLMApi", "Checking Ollama account at " + endpoint);

    var xhr = new XMLHttpRequest();
    xhr.open("POST", endpoint, true);
    xhr.setRequestHeader("Authorization", "Bearer " + apiKey);
    xhr.setRequestHeader("Content-Type", "application/json");
    xhr.onreadystatechange = function() {
        if (xhr.readyState !== XMLHttpRequest.DONE) return;
        logVerbose("LLMApi", "Ollama /api/me status " + xhr.status);
        if (xhr.status === 200) {
            try {
                var data = JSON.parse(xhr.responseText);
                var account = {
                    email: data.Email || "",
                    name: data.Name || "",
                    plan: data.Plan || "",
                    subscriptionEnd: (data.SubscriptionPeriodEnd && data.SubscriptionPeriodEnd.Valid)
                        ? data.SubscriptionPeriodEnd.Time : ""
                };
                callback(true, account, null);
            } catch (e) {
                callback(false, null, "Invalid response: " + e.toString());
            }
        } else {
            var message = "HTTP " + xhr.status;
            try {
                var err = JSON.parse(xhr.responseText);
                if (err.error) message = err.error;
            } catch (e) { /* ignore */ }
            callback(false, null, message);
        }
    };
    xhr.onerror = function() {
        callback(false, null, "Network error");
    };
    xhr.send("");
}

// --- Models ---

function getAliasModels(aliasId) {
    return _api.getAliasModels(aliasId);
}

// Vision capability helpers (isModelVisionCapable, isModelVisionKnown,
// checkOllamaModelVision) come directly from AliasManager.js, which is loaded via
// Qt.include above. Qt.include merges those functions into this library's scope, so
// QML can call them as LLMApi.isModelVisionCapable(...) etc. without a wrapper here.
// NOTE: Do NOT redeclare them with the same name in this file - a same-name wrapper
// would shadow the AliasManager version and recurse into itself. - Claude Generated

// errorCallback is not optional for callers that track pending fetches: AliasManager's
// xhr.ontimeout routes ONLY to errorCallback, so a timing-out host would otherwise call
// nothing at all and leave a busy counter stuck forever. - Claude Generated
function fetchModelsForAlias(aliasId, callback, errorCallback) {
    _api.fetchModelsForAlias(aliasId, callback || null, errorCallback || null);
}

/**
 * Fetch models for a provider type without creating an alias.
 * Creates a temporary alias, fetches models, then removes it.
 */
function fetchModelsForType(type, url, apiKey, callback, errorCallback) {
    var tempId = "__temp_fetch_" + Date.now();
    _api.addAlias(tempId, "Temp", type, url, apiKey, "", "", 10000, "", false, undefined, undefined, "");
    _api.fetchModelsForAlias(tempId, function(models) {
        _api.removeAlias(tempId);
        callback && callback(models);
    }, function(error) {
        _api.removeAlias(tempId);
        errorCallback && errorCallback(error);
    });
}

// --- Favorites ---

function getAliasFavoriteModel(aliasId) {
    return _api.getFavoriteModel(aliasId);
}

function getAliasFavoriteModels(aliasId) {
    return _api.getFavoriteModels(aliasId);
}

function setAliasFavoriteModels(aliasId, models) {
    return _api.setFavoriteModels(aliasId, models);
}

function isAliasFavoriteModel(aliasId, model) {
    return _api.isFavoriteModel(aliasId, model);
}

// --- Manual vision tags ---

function isAliasVisionModelTagged(aliasId, model) {
    return isVisionModelTagged(aliasId, model);
}

function toggleAliasVisionModel(aliasId, model) {
    return toggleVisionModel(aliasId, model);
}

// --- Web tools ---
// Web tools are configured globally (Settings → Web tools), not per alias. The per-session
// enable is applied transiently to the in-memory alias via withTemporaryWebToolOverride below.

// --- Persistence ---

function loadProviderAliases(jsonStr) {
    _api.loadAliases(jsonStr);
}

function saveProviderAliases() {
    return _api.saveAliases();
}

// --- Content generation ---

// The API key is resolved from the alias internally.
// options (optional): { systemPrompt, toolLabels, maxToolIterations, webToolOrder,
// ollamaWebApiKey, jinaApiKey, autoFetchUrls, assistant, cancelToken, progressCallback,
// thinkingCallback(text, kind, count) } - Claude Generated
// callback(text, thinking): what the model thought is never part of text (ApiAbstraction.js
// "The model's thinking").
function generateContent(aliasId, model, prompt, history, callback, errorCallback, streamCallback, options) {
    _api.generate(aliasId, model, prompt, history, callback, errorCallback, streamCallback, options);
}

function generateContentWithImages(aliasId, model, prompt, history, images, callback, errorCallback, streamCallback, options) {
    _api.generateWithImages(aliasId, model, prompt, history, images, callback, errorCallback, streamCallback, options);
}

// Claude Generated: stop button (docs/UX_REVIEW.md F4). newCancelToken() gives a token for one
// generation; pass it as options.cancelToken to generateContent/generateContentWithImages.
// cancelGeneration(token) aborts that generation's in-flight requests (chat request, tool-loop
// iterations, web-tool calls) and silences its callbacks; returns the number aborted.
function newCancelToken() {
    return createCancelToken();
}

function cancelGeneration(token) {
    return _api.cancel(token);
}

// Claude Generated: the model's maximum context window for the compaction threshold
// (docs/ASSISTANT.md "Compaction"). callback(tokens, source), tokens 0 = unknown; cached per
// alias+model, see ApiAbstraction.fetchContextWindow. cachedContextWindow() never sends a request.
// This is the "auto" part; ChatPage combines it with aliasContextWindow() (compactEffectiveWindow).
function fetchContextWindow(aliasId, model, callback) {
    _api.fetchContextWindow(aliasId, model, callback);
}

function cachedContextWindow(aliasId, model) {
    return _api.cachedContextWindow(aliasId, model);
}

// Claude Generated: the manual context window for a model (tokens; 0 = Automatic), through
// resolveAlias: the model's own override (model picker), else the provider default (provider
// settings), else 0. Pass the model; without one only the provider default is returned.
// (AliasManager's getAliasContextWindow/setAliasContextWindow, getModelContextWindow,
// getModelContextWindowOverride and setModelContextWindow are reachable as LLMApi.* directly via
// Qt.include; no same-name wrapper here.)
function aliasContextWindow(aliasId, model) {
    return _api.manualContextWindow(aliasId, model);
}

// Claude Generated: the tool definitions a request would carry (same rule as the tool loop,
// ApiAbstraction._buildOllamaTools), for the size estimate of the compaction. webSearch: the
// chat's web toggle (it switches search and fetch together, see withTemporaryWebToolOverride).
// compact (Claude Generated): the short form of an economy-mode local alias (localCompactTools)
function requestToolDefinitions(assistantCfg, webSearch, webToolOrder, compact) {
    try {
        var assistantOn = !!assistantCfg && assistantToolDefinitions(assistantCfg).length > 0;
        return _api._buildOllamaTools({
            _enableWebSearch: !!webSearch,
            _enableWebFetch: !!webSearch,
            _webToolOrder: webToolOrder || null,
            _assistant: assistantOn ? assistantCfg : null,
            _compactTools: compact === true
        });
    } catch (e) {
        logError("LLMApi", "requestToolDefinitions failed: " + e);
        return [];
    }
}

// Claude Generated: temporarily set the alias web search / fetch flags for the next call.
// Restores the previous values after the call completes. Used by ChatPage so the per-session
// web search toggle does not have to be persisted in the alias config.
function withTemporaryWebToolOverride(aliasId, webSearchOverride, webFetchOverride, fn) {
    var alias = _api.getAlias(aliasId);
    if (!alias) {
        fn();
        return;
    }
    var prevSearch = alias.enableWebSearch;
    var prevFetch = alias.enableWebFetch;
    if (typeof webSearchOverride === 'boolean') alias.enableWebSearch = webSearchOverride;
    if (typeof webFetchOverride === 'boolean') alias.enableWebFetch = webFetchOverride;
    try {
        fn();
    } finally {
        alias.enableWebSearch = prevSearch;
        alias.enableWebFetch = prevFetch;
    }
}

// --- Image encoding ---
// Claude Generated - Copyright (C) 2024-2025 Conrad Hübler <Conrad.Huebler@gmx.net>

// Direct Uint8Array -> base64. Avoids Qt.btoa(), which in Qt5 QML UTF-8-encodes
// its input string before base64-encoding, doubling and corrupting binary data.
function _bytesToBase64(bytes) {
    var chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    var parts = [];
    var len = bytes.length;
    var chunk = "";
    var chunkCount = 0;
    var i, b1, b2, b3;
    for (i = 0; i + 3 <= len; i += 3) {
        b1 = bytes[i]; b2 = bytes[i + 1]; b3 = bytes[i + 2];
        chunk += chars.charAt(b1 >> 2)
              +  chars.charAt(((b1 & 0x03) << 4) | (b2 >> 4))
              +  chars.charAt(((b2 & 0x0F) << 2) | (b3 >> 6))
              +  chars.charAt(b3 & 0x3F);
        if (++chunkCount >= 256) {
            parts.push(chunk);
            chunk = "";
            chunkCount = 0;
        }
    }
    if (chunk.length > 0) parts.push(chunk);
    var rem = len - i;
    if (rem === 1) {
        b1 = bytes[i];
        parts.push(chars.charAt(b1 >> 2) + chars.charAt((b1 & 0x03) << 4) + "==");
    } else if (rem === 2) {
        b1 = bytes[i]; b2 = bytes[i + 1];
        parts.push(chars.charAt(b1 >> 2)
                 + chars.charAt(((b1 & 0x03) << 4) | (b2 >> 4))
                 + chars.charAt((b2 & 0x0F) << 2) + "=");
    }
    return parts.join("");
}

function encodeImageToBase64(imagePath, callback) {
    // Convert QML Url object to string if needed
    var cleanPath = imagePath.toString();
    if (cleanPath.indexOf("file://") === 0) {
        cleanPath = cleanPath.substring(7);
    }
    // Handle Sailfish content URLs that may have multiple slashes
    if (cleanPath.indexOf("///") === 0) {
        cleanPath = cleanPath.substring(2); // "///path" -> "/path"
    }

    var mimeType = "image/jpeg";
    var ext = cleanPath.split('.').pop().toLowerCase();
    if (ext === "png") mimeType = "image/png";
    else if (ext === "gif") mimeType = "image/gif";
    else if (ext === "webp") mimeType = "image/webp";
    else if (ext === "bmp") mimeType = "image/bmp";

    logVerbose("LLMApi", "Reading image: " + cleanPath + " (" + mimeType + ")");

    var xhr = new XMLHttpRequest();
    xhr.open("GET", "file://" + cleanPath, true);
    xhr.responseType = "arraybuffer";
    xhr.timeout = 30000;
    xhr.ontimeout = function() {
        logError("LLMApi", "Timeout reading image: " + cleanPath);
        callback(null);
    };
    xhr.onerror = function() {
        logError("LLMApi", "XHR error reading image: " + cleanPath);
        callback(null);
    };
    xhr.onreadystatechange = function() {
        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (xhr.status === 200 || xhr.status === 0) {
                try {
                    var arrayBuffer = xhr.response;
                    if (!arrayBuffer || !(arrayBuffer instanceof ArrayBuffer)) {
                        logError("LLMApi", "No arraybuffer response for " + cleanPath);
                        callback(null);
                        return;
                    }
                    var bytes = new Uint8Array(arrayBuffer);
                    // Qt.btoa() UTF-8-encodes its input before base64-encoding, which corrupts
                    // binary data (every byte >= 0x80 becomes 2 bytes). Encode bytes directly.
                    var base64 = _bytesToBase64(bytes);
                    logInfo("LLMApi", "Encoded image " + cleanPath + ": " + bytes.length + " bytes -> " + base64.length + " base64 chars");
                    callback({ data: base64, mimeType: mimeType, originalPath: cleanPath });
                } catch (e) {
                    logError("LLMApi", "Exception encoding " + cleanPath + ": " + e);
                    callback(null);
                }
            } else {
                logError("LLMApi", "HTTP status " + xhr.status + " reading " + cleanPath);
                callback(null);
            }
        }
    };
    xhr.send();
}

function encodeImages(imagePaths, callback) {
    if (!imagePaths || imagePaths.length === 0) {
        callback([]);
        return;
    }
    logVerbose("LLMApi", "Encoding " + imagePaths.length + " image(s)");
    var results = [];
    var completed = 0;
    var total = imagePaths.length;
    var failed = 0;
    for (var i = 0; i < total; i++) {
        encodeImageToBase64(imagePaths[i], function(result) {
            if (result) {
                results.push(result);
            } else {
                failed++;
            }
            completed++;
            if (completed === total) {
                logInfo("LLMApi", "Image encoding done: " + results.length + "/" + total + " succeeded" + (failed > 0 ? " (" + failed + " failed)" : ""));
                callback(results);
            }
        });
    }
}

logNormal("LLMApi", "Initialized with ApiAbstraction layer (" + _api.getProviderIds().length + " providers)");