// Alias Manager - Runtime provider alias system
// Claude Generated - Bridges user-created aliases with config templates

.pragma library

Qt.include("DebugLogger.js")

// Alias storage - keyed by aliasId
var providerAliases = {};

// Availability status per alias
var aliasAvailability = {};

// Cached models per alias
var aliasModels = {};

// Cached per-model vision capability for Ollama aliases (aliasId -> { modelName: bool })
var aliasModelVision = {};

// --- Local on-device server, type "local" (bmoe-server, docs/LOCAL_MODEL.md). Claude Generated ---
// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
var LOCAL_TYPE = "local";
var LOCAL_URL = "http://127.0.0.1:8765/v1";
var LOCAL_TIMEOUT_MS = 600000;       // alias.timeout default; a generation may take three times this
var LOCAL_PING_TIMEOUT_MS = 10000;   // status and model list: these answer at once or not at all
var LOCAL_CONTEXT_WINDOW = 16384;    // provider default, the server's report (/props) can lower it
var LOCAL_UNIT = "bmoe-server.service";
var LOCAL_THINKING_BUDGET = 512;     // tokens of thinking per request, option "Limited"
var LOCAL_MAX_TOKENS = 4096;         // max_tokens; the server counts the thinking into it

/** Default alias.timeout (ms) of a provider type. */
function defaultTimeoutForType(type) {
    return type === LOCAL_TYPE ? LOCAL_TIMEOUT_MS : 10000;
}

/** True for types that work without an API key. */
function isKeylessType(type) {
    return type === "ollama" || type === LOCAL_TYPE;
}

/** True when a chat request with this alias may go out: a key, the local server, or a localhost Ollama. */
function aliasIsReady(alias) {
    return !!alias && (!!alias.api_key || alias.type === LOCAL_TYPE
                       || (!!alias.url && alias.url.indexOf("localhost:11434") !== -1));
}

/** True when the app may ask this alias for its model list by itself. */
function aliasCanListModels(alias) {
    return !!alias && (!!alias.api_key || alias.type === LOCAL_TYPE);
}

function isLocalAlias(aliasId) {
    return !!providerAliases[aliasId] && providerAliases[aliasId].type === LOCAL_TYPE;
}

/** Base URL as typed -> with scheme, without trailing slashes, ending in /v1; "" gives the default. */
function normalizeLocalUrl(url) {
    var u = String(url || "").replace(/^\s+|\s+$/g, "").replace(/\/+$/, "");
    if (!u) return LOCAL_URL;
    if (!/^https?:\/\//i.test(u)) u = "http://" + u;
    return /\/v1$/.test(u) ? u : u + "/v1";
}

/** The server's root (where /health and /props are) from its base URL. */
function localServerRoot(url) {
    return normalizeLocalUrl(url).replace(/\/v1$/, "");
}

/**
 * The server state from the answer to GET /health: "running" | "loading" | "off".
 * status 0 = no connection. HTTP 5xx, or JSON with a status other than "ok", means the server is
 * there but not ready ("loading"; what bmoe-server really answers while it loads is not verified).
 * Any other answer (e.g. 404 of a server without /health) counts as running.
 */
function classifyLocalHealth(status, body) {
    if (!(status > 0)) return "off";
    if (status >= 500) return "loading";
    var json = null;
    try { json = JSON.parse(body); } catch (e) { json = null; }
    if (json && typeof json === "object" && json.status !== undefined
            && String(json.status).toLowerCase() !== "ok") return "loading";
    return "running";
}

/** Remember a state found by a status check ("running" is shown as "available" like other types). */
function setLocalServerState(aliasId, state) {
    if (!isLocalAlias(aliasId)) return;
    aliasAvailability[aliasId] = state === "running" ? "available" : state;
}

/** A systemd user unit name, or the default for anything else. */
function normalizeUnitName(name) {
    var n = String(name || "").replace(/^\s+|\s+$/g, "");
    if (n && n.indexOf(".") === -1) n += ".service";
    return /^[A-Za-z0-9:_@\\.\-]+\.service$/.test(n) ? n : LOCAL_UNIT;
}

/** The option "Thinking" of a local alias: "off" | "limited" (default) | "free". Claude Generated */
function normalizeThinkingMode(mode) {
    return mode === "off" || mode === "free" ? mode : "limited";
}

/** A token count of a local alias: a positive integer, else the default. Claude Generated */
function _tokensOr(value, fallback) {
    var n = Math.floor(Number(value));
    return isFinite(n) && n > 0 ? n : fallback;
}

function _fillLocalDefaults(alias) {
    alias.thinkingMode = normalizeThinkingMode(alias.thinkingMode);
    alias.thinkingBudget = _tokensOr(alias.thinkingBudget, LOCAL_THINKING_BUDGET);
    alias.maxAnswerTokens = _tokensOr(alias.maxAnswerTokens, LOCAL_MAX_TOKENS);
    if (typeof alias.economyMode !== "boolean") alias.economyMode = true;
    if (alias.economyTools !== "none") alias.economyTools = "compact";
    alias.serverUnit = normalizeUnitName(alias.serverUnit);
}

/**
 * Options of a local alias: { local, economy, tools: "full"|"compact"|"none", unit,
 * thinking: "off"|"limited"|"free", thinkingBudget, maxTokens }. For another type the last three are
 * the defaults a new local alias gets (the edit dialog starts with them).
 */
function getLocalOptions(aliasId) {
    var alias = providerAliases[aliasId];
    if (!alias || alias.type !== LOCAL_TYPE) return { local: false, economy: false, tools: "full", unit: "",
                                                      thinking: "limited", thinkingBudget: LOCAL_THINKING_BUDGET, maxTokens: LOCAL_MAX_TOKENS };
    var economy = alias.economyMode !== false;
    return { local: true, economy: economy,
             tools: economy ? (alias.economyTools === "none" ? "none" : "compact") : "full",
             unit: normalizeUnitName(alias.serverUnit),
             thinking: normalizeThinkingMode(alias.thinkingMode),
             thinkingBudget: _tokensOr(alias.thinkingBudget, LOCAL_THINKING_BUDGET),
             maxTokens: _tokensOr(alias.maxAnswerTokens, LOCAL_MAX_TOKENS) };
}

/** Set { economyMode, economyTools, serverUnit, thinkingMode, thinkingBudget, maxAnswerTokens } of a local alias; absent fields stay. In memory only. */
function setLocalOptions(aliasId, opts) {
    var alias = providerAliases[aliasId];
    if (!alias || alias.type !== LOCAL_TYPE || !opts) return false;
    if (typeof opts.economyMode === "boolean") alias.economyMode = opts.economyMode;
    if (opts.economyTools) alias.economyTools = opts.economyTools;
    if (opts.serverUnit !== undefined) alias.serverUnit = opts.serverUnit;
    if (opts.thinkingMode !== undefined) alias.thinkingMode = opts.thinkingMode;
    if (opts.thinkingBudget !== undefined) alias.thinkingBudget = opts.thinkingBudget;
    if (opts.maxAnswerTokens !== undefined) alias.maxAnswerTokens = opts.maxAnswerTokens;
    _fillLocalDefaults(alias);
    return true;
}

/**
 * Change the type of an alias (edit dialog). The time limit follows the new type; the cached model
 * list belongs to the old server and is dropped. In memory only.
 */
function setAliasType(aliasId, type) {
    var alias = providerAliases[aliasId];
    if (!alias || !type || alias.type === type) return false;
    var wasLocal = alias.type === LOCAL_TYPE;
    alias.type = type;
    if (type === LOCAL_TYPE) {
        alias.url = normalizeLocalUrl(alias.url);
        alias.api_key = "";
        _fillLocalDefaults(alias);
    }
    if (type === LOCAL_TYPE || wasLocal) alias.timeout = defaultTimeoutForType(type);
    aliasModels[aliasId] = [];
    aliasAvailability[aliasId] = "unchecked";
    logInfo("AliasManager", "Type of " + aliasId + " changed to " + type);
    return true;
}

/**
 * Add a provider alias
 * @param {string} aliasId - Unique alias identifier
 * @param {string} name - Human-readable name
 * @param {string} type - Provider type (must exist in config)
 * @param {string} url - Base URL override
 * @param {string} apiKey - API key
 * @param {string} port - Port (optional)
 * @param {string} description - Description
 * @param {number} timeout - Request timeout in ms
 * @param {string} favoriteModel - Primary favorite model
 * @param {boolean} enableThinking - Enable thinking mode
 * @param {number} contextWindow - Context window in tokens (optional; 0/absent = Automatic)
 * @returns {boolean} True if added successfully
 */
function addAlias(aliasId, name, type, url, apiKey, port, description, timeout, favoriteModel, enableThinking, contextWindow) {
    if (!aliasId || !type) {
        logError("AliasManager", "aliasId and type are required");
        return false;
    }

    var alias = {
        name: name || aliasId,
        type: type,
        url: url || "",
        api_key: apiKey || "",
        port: port || "",
        description: description || "",
        timeout: timeout || defaultTimeoutForType(type),
        favoriteModel: favoriteModel || "",
        favoriteModels: favoriteModel ? [favoriteModel] : [],
        visionModels: [],
        enableThinking: enableThinking || false,
        contextWindow: _normalizeAliasContextWindow(contextWindow),
        modelContextWindows: {}
    };
    if (type === LOCAL_TYPE) {
        // No key, base URL ending in /v1, the server's usual window as default. Claude Generated
        alias.url = normalizeLocalUrl(alias.url);
        alias.api_key = "";
        if (contextWindow === undefined || contextWindow === null) alias.contextWindow = LOCAL_CONTEXT_WINDOW;
        _fillLocalDefaults(alias);
    }

    providerAliases[aliasId] = alias;
    aliasAvailability[aliasId] = "unchecked";
    aliasModels[aliasId] = [];

    logInfo("AliasManager", "Added alias: " + aliasId + " (" + name + ") type=" + type);
    return true;
}

/**
 * Remove a provider alias
 * @param {string} aliasId - Alias identifier
 * @returns {boolean} True if removed
 */
function removeAlias(aliasId) {
    if (!providerAliases[aliasId]) {
        logError("AliasManager", "Alias not found: " + aliasId);
        return false;
    }

    delete providerAliases[aliasId];
    delete aliasAvailability[aliasId];
    delete aliasModels[aliasId];

    logInfo("AliasManager", "Removed alias: " + aliasId);
    return true;
}

/**
 * Get all alias IDs
 * @returns {array} Array of alias ID strings
 */
function getAliasIds() {
    return Object.keys(providerAliases);
}

/**
 * Get alias object by ID
 * @param {string} aliasId - Alias identifier
 * @returns {object|null} Alias object or null
 */
function getAlias(aliasId) {
    return providerAliases[aliasId] || null;
}

/**
 * Update alias properties
 * @param {string} aliasId - Alias identifier
 * @param {string} name - New name (optional)
 * @param {string} url - New URL (optional)
 * @param {string} apiKey - New API key (optional)
 * @param {string} description - New description (optional)
 * @param {number} timeout - New timeout (optional)
 * @param {string} favoriteModel - New favorite model (optional)
 * @param {boolean} enableThinking - New thinking mode (optional)
 * @param {number} contextWindow - Context window in tokens (optional; 0 = Automatic,
 *                                 undefined/null = unchanged)
 * @returns {boolean} True if updated
 */
function updateAlias(aliasId, name, url, apiKey, description, timeout, favoriteModel, enableThinking, contextWindow) {
    var alias = providerAliases[aliasId];
    if (!alias) {
        logError("AliasManager", "Alias not found for update: " + aliasId);
        return false;
    }

    if (name) alias.name = name;
    if (url) alias.url = alias.type === LOCAL_TYPE ? normalizeLocalUrl(url) : url;
    if (description) alias.description = description;
    if (timeout) alias.timeout = timeout;

    // API key and favorites can always be updated
    if (apiKey !== undefined && apiKey !== null) alias.api_key = alias.type === LOCAL_TYPE ? "" : apiKey;
    if (favoriteModel) {
        alias.favoriteModel = favoriteModel;
        if (!alias.favoriteModels) alias.favoriteModels = [];
        if (alias.favoriteModels.indexOf(favoriteModel) === -1) {
            alias.favoriteModels.unshift(favoriteModel);
        }
    }
    if (typeof enableThinking !== 'undefined') {
        alias.enableThinking = enableThinking;
    }
    if (contextWindow !== undefined && contextWindow !== null) {
        alias.contextWindow = _normalizeAliasContextWindow(contextWindow);
    }

    logInfo("AliasManager", "Updated alias: " + aliasId);
    return true;
}

/**
 * Resolve an alias to a merged provider configuration
 * Takes the config template for the alias's type and overlays alias-specific values
 * @param {string} aliasId - Alias identifier
 * @param {object} config - Loaded API configuration
 * @returns {object|null} Resolved provider object or null on error
 */
function resolveAlias(aliasId, config) {
    var alias = providerAliases[aliasId];
    if (!alias) {
        logError("AliasManager", "Alias not found: " + aliasId);
        return null;
    }

    if (!config || !config.api_endpoints) {
        logError("AliasManager", "Invalid configuration provided");
        return null;
    }

    var template = config.api_endpoints[alias.type];
    if (!template) {
        logError("AliasManager", "Provider type '" + alias.type + "' not found in config");
        return null;
    }

    // Deep-copy the template
    var resolved = JSON.parse(JSON.stringify(template));

    // Override with alias-specific values
    if (alias.url) resolved.base_url = alias.url;

    // Store alias metadata for use by request building and response parsing
    resolved._aliasId = aliasId;
    resolved._aliasName = alias.name;
    resolved._type = alias.type;
    resolved._apiKey = alias.api_key;
    resolved._timeout = alias.timeout || defaultTimeoutForType(alias.type);
    resolved._favoriteModel = alias.favoriteModel;
    resolved._enableThinking = alias.enableThinking;
    // Thinking and answer length of the on-device server, see _applyLocalOptions. Claude Generated
    if (alias.type === LOCAL_TYPE) resolved._localOptions = getLocalOptions(aliasId);
    // Context window typed by the user (0 = Automatic: use what the provider reports), for the
    // compaction threshold of every chat (docs/ASSISTANT.md "Compaction"). _contextWindow is the
    // provider default; _modelContextWindows the per-model overrides (a copy). Resolve the value
    // for one model with _manualContextWindowFor(). Claude Generated
    resolved._contextWindow = _normalizeAliasContextWindow(alias.contextWindow);
    resolved._modelContextWindows = _copyModelContextWindows(alias.modelContextWindows);
    // Web-tool enable is not persisted on the alias; it is applied transiently per call via
    // withTemporaryWebToolOverride (global per-session toggle). Claude Generated
    resolved._enableWebSearch = alias.enableWebSearch;
    resolved._enableWebFetch = alias.enableWebFetch;

    // If template doesn't have a type field, set it from the alias
    if (!resolved.type) resolved.type = alias.type;

    return resolved;
}

// --- Context window setting (Claude Generated) ---

/**
 * A context window value as stored: a positive integer, else 0 (= Automatic).
 * Accepts numbers and digit strings (with optional spaces, dots or commas as thousands
 * separators, e.g. "1,048,576").
 */
function _normalizeAliasContextWindow(v) {
    if (typeof v === "string") v = v.replace(/[\s.,']/g, "");
    var n = typeof v === "number" ? v : (typeof v === "string" && /^\d+$/.test(v) ? parseInt(v, 10) : 0);
    return isFinite(n) && n > 0 ? Math.floor(n) : 0;
}

/**
 * The context window set for an alias (tokens; 0 = Automatic).
 * @param {string} aliasId - Alias identifier
 * @returns {number}
 */
function getAliasContextWindow(aliasId) {
    var alias = providerAliases[aliasId];
    return alias ? _normalizeAliasContextWindow(alias.contextWindow) : 0;
}

/**
 * Set the context window of an alias (0 = Automatic). Only in memory: the caller must save
 * the aliases (providerAliasesConfig.value = LLMApi.saveProviderAliases()).
 * @param {string} aliasId - Alias identifier
 * @param {number|string} tokens - Window in tokens
 * @returns {boolean} True if the alias exists
 */
function setAliasContextWindow(aliasId, tokens) {
    var alias = providerAliases[aliasId];
    if (!alias) return false;
    alias.contextWindow = _normalizeAliasContextWindow(tokens);
    logInfo("AliasManager", "Context window of " + aliasId + ": "
            + (alias.contextWindow > 0 ? alias.contextWindow + " tokens" : "automatic"));
    return true;
}

// --- Per-model context window override (Claude Generated) ---
// alias.modelContextWindows = { "<model name>": tokens }. Lookup order for one model (the
// "manual" window): the model's own value if > 0, else the provider default (alias.contextWindow)
// if > 0, else 0 (none). Entries are never pruned when a model disappears (like favorites).

/** A clean copy of a stored override map: only positive integer entries. */
function _copyModelContextWindows(map) {
    var out = {};
    if (!map || typeof map !== "object" || Array.isArray(map)) return out;
    for (var m in map) {
        if (!map.hasOwnProperty(m)) continue;
        var t = _normalizeAliasContextWindow(map[m]);
        if (t > 0) out[m] = t;
    }
    return out;
}

/**
 * The manual window for a model from a default and an override map (pure, no alias lookup).
 * @param {number} defaultTokens - provider default (0 = none)
 * @param {object} map - { model: tokens }
 * @param {string} model - model name
 * @returns {number} tokens, 0 = none
 */
function _manualContextWindowFor(defaultTokens, map, model) {
    var own = (model && map && map.hasOwnProperty(model)) ? _normalizeAliasContextWindow(map[model]) : 0;
    if (own > 0) return own;
    var d = _normalizeAliasContextWindow(defaultTokens);
    return d > 0 ? d : 0;
}

/**
 * The model's own context window override (tokens; 0 = none, the provider default applies).
 * @param {string} aliasId - Alias identifier
 * @param {string} model - Model name
 * @returns {number}
 */
function getModelContextWindowOverride(aliasId, model) {
    var alias = providerAliases[aliasId];
    if (!alias || !model || !alias.modelContextWindows
            || !alias.modelContextWindows.hasOwnProperty(model)) return 0;
    return _normalizeAliasContextWindow(alias.modelContextWindows[model]);
}

/**
 * The manual context window for a model: its override, else the provider default, else 0.
 * @param {string} aliasId - Alias identifier
 * @param {string} model - Model name (empty: the provider default)
 * @returns {number}
 */
function getModelContextWindow(aliasId, model) {
    var alias = providerAliases[aliasId];
    if (!alias) return 0;
    return _manualContextWindowFor(alias.contextWindow, alias.modelContextWindows, model);
}

/**
 * Set the context window override of one model; 0, empty or invalid removes it. Only in
 * memory: the caller must save the aliases (providerAliasesConfig.value = LLMApi.saveProviderAliases()).
 * @param {string} aliasId - Alias identifier
 * @param {string} model - Model name
 * @param {number|string} tokens - Window in tokens
 * @returns {boolean} True if the alias exists and a model was given
 */
function setModelContextWindow(aliasId, model, tokens) {
    var alias = providerAliases[aliasId];
    if (!alias || !model) return false;
    if (!alias.modelContextWindows || typeof alias.modelContextWindows !== "object"
            || Array.isArray(alias.modelContextWindows)) alias.modelContextWindows = {};
    var t = _normalizeAliasContextWindow(tokens);
    if (t > 0) alias.modelContextWindows[model] = t;
    else delete alias.modelContextWindows[model];
    logInfo("AliasManager", "Context window of " + aliasId + " / " + model + ": "
            + (t > 0 ? t + " tokens" : "provider default"));
    return true;
}

/**
 * Get availability status for an alias
 * @param {string} aliasId - Alias identifier
 * @returns {string} Status string
 */
function getAvailability(aliasId) {
    return aliasAvailability[aliasId] || "unchecked";
}

/**
 * Check alias availability by pinging the provider
 * @param {string} aliasId - Alias identifier
 * @param {object} config - Loaded API configuration
 * @param {function} callback - Callback with (available: bool, status: string)
 */
function checkAvailability(aliasId, config, callback) {
    var alias = providerAliases[aliasId];
    if (!alias) {
        callback && callback(false, "Alias not found");
        return;
    }

    // No API key needed for Ollama and the local server
    if (!alias.api_key && !isKeylessType(alias.type)) {
        aliasAvailability[aliasId] = "no_key";
        callback && callback(false, "No API key configured");
        return;
    }

    aliasAvailability[aliasId] = "checking";

    var xhr = new XMLHttpRequest();
    xhr.timeout = alias.type === LOCAL_TYPE ? LOCAL_PING_TIMEOUT_MS : (alias.timeout || 10000);

    xhr.ontimeout = function() {
        aliasAvailability[aliasId] = "timeout";
        callback && callback(false, "Timeout");
    };

    xhr.onreadystatechange = function() {
        if (xhr.readyState === XMLHttpRequest.DONE && alias.type === LOCAL_TYPE) {
            // The server state instead of "available". Claude Generated
            var state = classifyLocalHealth(xhr.status, xhr.responseText);
            setLocalServerState(aliasId, state);
            callback && callback(state === "running", state);
        } else if (xhr.readyState === XMLHttpRequest.DONE) {
            if (xhr.status === 200 || xhr.status === 401 || xhr.status === 403) {
                // Server reachable (401/403 = auth issue but server is there)
                aliasAvailability[aliasId] = "available";
                callback && callback(true, "Available");
            } else if (xhr.status === 0) {
                aliasAvailability[aliasId] = "timeout";
                callback && callback(false, "Network error");
            } else {
                aliasAvailability[aliasId] = "error";
                callback && callback(false, "HTTP " + xhr.status);
            }
        }
    };

    try {
        // Build ping URL based on provider type
        var pingUrl = alias.url;
        if (alias.type === "ollama") {
            pingUrl += "/api/tags";
        } else if (alias.type === "openai") {
            pingUrl += "/models";
        } else if (alias.type === "gemini") {
            pingUrl = alias.url; // Already includes models base
        } else if (alias.type === "anthropic") {
            // Anthropic has no models endpoint - just ping the base
            pingUrl += "/messages";
        } else if (alias.type === LOCAL_TYPE) {
            pingUrl = localServerRoot(alias.url) + "/health";
        }

        xhr.open("GET", pingUrl, true);

        // Set auth headers for ping
        if (alias.type === "gemini" && alias.api_key) {
            xhr.setRequestHeader("x-goog-api-key", alias.api_key);
        } else if (alias.api_key) {
            xhr.setRequestHeader("Authorization", "Bearer " + alias.api_key);
        }

        xhr.send();
    } catch (e) {
        aliasAvailability[aliasId] = "error";
        callback && callback(false, "Error: " + e.toString());
    }
}

/**
 * Get cached models for an alias
 * @param {string} aliasId - Alias identifier
 * @returns {array} Array of model name strings
 */
function getModels(aliasId) {
    return aliasModels[aliasId] || [];
}

/**
 * Set cached models for an alias
 * @param {string} aliasId - Alias identifier
 * @param {array} models - Array of model name strings
 */
function setModels(aliasId, models) {
    aliasModels[aliasId] = models || [];
}

/**
 * Fetch models from the provider API and cache them
 * @param {string} aliasId - Alias identifier
 * @param {object} config - Loaded API configuration
 * @param {function} callback - Callback with models array
 * @param {function} errorCallback - Error callback
 */
function fetchModels(aliasId, config, callback, errorCallback) {
    var alias = providerAliases[aliasId];
    if (!alias) {
        errorCallback && errorCallback("Alias not found");
        return;
    }

    var resolved = resolveAlias(aliasId, config);
    if (!resolved) {
        errorCallback && errorCallback("Failed to resolve alias");
        return;
    }

    // Anthropic has no models endpoint
    if (alias.type === 'anthropic') {
        var defaults = resolved.defaultModels || [];
        aliasModels[aliasId] = defaults;
        callback && callback(defaults);
        return;
    }

    // Build models URL
    var modelsUrl = buildEndpointUrl(resolved, 'models', {}, {apiKey: alias.api_key});
    if (!modelsUrl) {
        // No models endpoint - use defaults
        var defaults = resolved.defaultModels || [];
        aliasModels[aliasId] = defaults;
        callback && callback(defaults);
        return;
    }

    var xhr = new XMLHttpRequest();
    xhr.timeout = alias.type === LOCAL_TYPE ? LOCAL_PING_TIMEOUT_MS : (alias.timeout || 10000);

    xhr.ontimeout = function() {
        errorCallback && errorCallback("Models fetch timeout");
    };

    xhr.onreadystatechange = function() {
        if (xhr.readyState === XMLHttpRequest.DONE) {
            if (xhr.status === 200) {
                try {
                    var response = JSON.parse(xhr.responseText);
                    var models = extractModels(response, resolved);
                    aliasModels[aliasId] = models;
                    callback && callback(models);
                } catch (e) {
                    errorCallback && errorCallback("Failed to parse models response");
                }
            } else if (alias.type === LOCAL_TYPE) {
                // Server off or loading: keep the list fetched before. Claude Generated
                errorCallback && errorCallback(xhr.status > 0 ? "HTTP " + xhr.status : "Local server not reachable");
            } else {
                // Fall back to default models on error
                var defaults = resolved.defaultModels || [];
                aliasModels[aliasId] = defaults;
                callback && callback(defaults);
            }
        }
    };

    try {
        xhr.open('GET', modelsUrl, true);
        var headers = buildHeaders(resolved, alias.api_key);
        for (var headerName in headers) {
            if (headers.hasOwnProperty(headerName)) {
                xhr.setRequestHeader(headerName, headers[headerName]);
            }
        }
        xhr.send();
    } catch (e) {
        var defaults = resolved.defaultModels || [];
        aliasModels[aliasId] = defaults;
        callback && callback(defaults);
    }
}

// --- Favorite model management ---

function getFavoriteModel(aliasId) {
    var alias = providerAliases[aliasId];
    return alias ? alias.favoriteModel : "";
}

function setFavoriteModel(aliasId, model) {
    var alias = providerAliases[aliasId];
    if (alias) {
        alias.favoriteModel = model;
        if (!alias.favoriteModels) alias.favoriteModels = [];
        if (alias.favoriteModels.indexOf(model) === -1) {
            alias.favoriteModels.unshift(model);
        }
        return true;
    }
    return false;
}

function getFavoriteModels(aliasId) {
    var alias = providerAliases[aliasId];
    if (alias) {
        if (!alias.favoriteModels && alias.favoriteModel) {
            alias.favoriteModels = [alias.favoriteModel];
        }
        return alias.favoriteModels || [];
    }
    return [];
}

function setFavoriteModels(aliasId, models) {
    var alias = providerAliases[aliasId];
    if (alias && Array.isArray(models)) {
        alias.favoriteModels = models.slice();
        alias.favoriteModel = models.length > 0 ? models[0] : "";
        return true;
    }
    return false;
}

function addFavoriteModel(aliasId, model) {
    var alias = providerAliases[aliasId];
    if (alias && model) {
        if (!alias.favoriteModels) alias.favoriteModels = [];
        if (alias.favoriteModels.indexOf(model) === -1) {
            alias.favoriteModels.push(model);
            return true;
        }
    }
    return false;
}

function removeFavoriteModel(aliasId, model) {
    var alias = providerAliases[aliasId];
    if (alias && model && alias.favoriteModels) {
        var index = alias.favoriteModels.indexOf(model);
        if (index !== -1) {
            alias.favoriteModels.splice(index, 1);
            if (alias.favoriteModel === model) {
                alias.favoriteModel = alias.favoriteModels.length > 0 ? alias.favoriteModels[0] : "";
            }
            return true;
        }
    }
    return false;
}

function isFavoriteModel(aliasId, model) {
    var favorites = getFavoriteModels(aliasId);
    return favorites.indexOf(model) !== -1;
}

/**
 * Order a model list favorites-first, then the rest alphabetically.
 * Single source of truth for the whole app - callers reach it as
 * LLMApi.sortModelsByFavorites() via the Qt.include merge in LLMApi.js.
 * - Claude Generated
 */
function sortModelsByFavorites(models, aliasId) {
    var favorites = getFavoriteModels(aliasId) || [];
    var list = (models || []).slice();

    // When nothing has been fetched/cached yet, surface the favorites so they
    // stay selectable. Once a real (non-empty) list exists it is authoritative:
    // a favorite missing from it was removed on the server and must NOT be
    // re-injected here. Note there is no pruning pass anywhere - such a stale
    // favorite is hidden, never deleted from the alias. - Claude Generated
    if (list.length === 0) {
        list = favorites.slice();
    }

    var favoriteModels = [];
    var otherModels = [];

    for (var i = 0; i < list.length; i++) {
        if (favorites.indexOf(list[i]) !== -1) {
            favoriteModels.push(list[i]);
        } else {
            otherModels.push(list[i]);
        }
    }

    // Favorites keep the user's preference order; the rest is alphabetical.
    favoriteModels.sort(function(a, b) {
        return favorites.indexOf(a) - favorites.indexOf(b);
    });
    otherModels.sort();

    return favoriteModels.concat(otherModels);
}

// --- Vision capability detection (Ollama /api/show, with per-alias cache) ---

function isModelVisionKnown(aliasId, modelName) {
    var visionMap = aliasModelVision[aliasId];
    return !!(visionMap && (modelName in visionMap));
}

function isModelVisionCapable(aliasId, modelName) {
    var alias = providerAliases[aliasId];
    if (!alias) return false;
    // Manual user tag always wins
    if (alias.visionModels && alias.visionModels.indexOf(modelName) !== -1) return true;
    if (alias.type === LOCAL_TYPE) return false;   // text only. Claude Generated
    if (alias.type !== 'ollama') return true;
    var visionMap = aliasModelVision[aliasId];
    if (!visionMap || !(modelName in visionMap)) return false;
    return visionMap[modelName];
}

function checkOllamaModelVision(aliasId, modelName, callback) {
    var alias = providerAliases[aliasId];
    if (!alias || alias.type !== 'ollama') {
        callback && callback(true);
        return;
    }
    var visionMap = aliasModelVision[aliasId];
    if (visionMap && (modelName in visionMap)) {
        callback && callback(visionMap[modelName]);
        return;
    }
    var showUrl = alias.url + "/api/show";
    var xhr = new XMLHttpRequest();
    xhr.timeout = 10000;
    xhr.onreadystatechange = function() {
        if (xhr.readyState === XMLHttpRequest.DONE) {
            var hasVision = false;
            if (xhr.status === 200) {
                try {
                    var resp = JSON.parse(xhr.responseText);
                    if (resp.capabilities) {
                        hasVision = resp.capabilities.indexOf("vision") !== -1;
                    } else if (resp.details && resp.details.families) {
                        hasVision = resp.details.families.indexOf("clip") !== -1;
                    }
                } catch (e) {
                    logError("AliasManager", "Failed to parse /api/show response: " + e);
                }
            }
            if (!aliasModelVision[aliasId]) aliasModelVision[aliasId] = {};
            aliasModelVision[aliasId][modelName] = hasVision;
            logInfo("AliasManager", "Vision check for " + modelName + ": " + hasVision);
            callback && callback(hasVision);
        }
    };
    try {
        xhr.open("POST", showUrl, true);
        if (alias.api_key) xhr.setRequestHeader("Authorization", "Bearer " + alias.api_key);
        xhr.setRequestHeader("Content-Type", "application/json");
        xhr.send(JSON.stringify({model: modelName}));
    } catch (e) {
        logError("AliasManager", "checkOllamaModelVision failed: " + e);
        callback && callback(false);
    }
}

// --- Manual vision tags (user-marked, persisted per alias) ---

function getVisionModels(aliasId) {
    var alias = providerAliases[aliasId];
    return (alias && alias.visionModels) ? alias.visionModels : [];
}

function isVisionModelTagged(aliasId, model) {
    var alias = providerAliases[aliasId];
    return !!(alias && alias.visionModels && alias.visionModels.indexOf(model) !== -1);
}

function addVisionModel(aliasId, model) {
    var alias = providerAliases[aliasId];
    if (!alias || !model) return false;
    if (!alias.visionModels) alias.visionModels = [];
    if (alias.visionModels.indexOf(model) === -1) {
        alias.visionModels.push(model);
        return true;
    }
    return false;
}

function removeVisionModel(aliasId, model) {
    var alias = providerAliases[aliasId];
    if (!alias || !alias.visionModels) return false;
    var idx = alias.visionModels.indexOf(model);
    if (idx !== -1) { alias.visionModels.splice(idx, 1); return true; }
    return false;
}

function toggleVisionModel(aliasId, model) {
    if (isVisionModelTagged(aliasId, model)) {
        removeVisionModel(aliasId, model);
        return false;
    }
    addVisionModel(aliasId, model);
    return true;
}

// --- Thinking mode ---

function setThinkingMode(aliasId, enabled) {
    var alias = providerAliases[aliasId];
    if (alias) {
        alias.enableThinking = enabled || false;
        return true;
    }
    return false;
}

function getThinkingMode(aliasId) {
    var alias = providerAliases[aliasId];
    return alias ? alias.enableThinking || false : false;
}

// Web tools are configured globally (Settings → Web tools), not per alias; there are no
// per-alias web-tool getters/setters. The per-session enable is applied transiently to the
// in-memory alias object by LLMApi.withTemporaryWebToolOverride. Claude Generated

// --- Persistence ---

/**
 * Load aliases from a JSON string
 * @param {string} jsonStr - JSON string of alias data
 * @param {object} config - Loaded API configuration for validation
 */
function loadAliases(jsonStr, config) {
    if (!jsonStr) {
        logInfo("AliasManager", "No alias data to load");
        return;
    }

    try {
        var data = JSON.parse(jsonStr);
        if (typeof data !== 'object') {
            logError("AliasManager", "Invalid alias data format");
            return;
        }

        for (var aliasId in data) {
            if (!data.hasOwnProperty(aliasId)) continue;

            var alias = data[aliasId];

            // Validate that alias type exists in config
            if (config && config.api_endpoints && alias.type) {
                if (!config.api_endpoints[alias.type]) {
                    logError("AliasManager", "Alias '" + aliasId + "' has unknown type: " + alias.type);
                    continue;
                }
            }

            // Ensure required fields
            if (!alias.favoriteModels) {
                alias.favoriteModels = alias.favoriteModel ? [alias.favoriteModel] : [];
            }
            if (!alias.visionModels) {
                alias.visionModels = [];
            }
            // Aliases saved before the context-window setting: Automatic. Claude Generated
            alias.contextWindow = _normalizeAliasContextWindow(alias.contextWindow);
            // Aliases saved before the per-model override: no overrides. Claude Generated
            alias.modelContextWindows = _copyModelContextWindows(alias.modelContextWindows);
            if (alias.type === LOCAL_TYPE) _fillLocalDefaults(alias);

            providerAliases[aliasId] = alias;
            if (!aliasAvailability[aliasId]) aliasAvailability[aliasId] = "unchecked";
            if (!aliasModels[aliasId]) aliasModels[aliasId] = [];
        }

        logInfo("AliasManager", "Loaded " + Object.keys(providerAliases).length + " aliases");
    } catch (e) {
        logError("AliasManager", "Failed to parse alias data: " + e.toString());
    }
}

/**
 * Save aliases to a JSON string
 * @returns {string} JSON string of alias data
 */
function saveAliases() {
    return JSON.stringify(providerAliases);
}

/**
 * Clear all aliases (for testing)
 */
function clearAliases() {
    providerAliases = {};
    aliasAvailability = {};
    aliasModels = {};
}