// Copyright (C) 2024 - 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Debug logging system for SailorAI and its API abstraction layer.
// Two identical copies: qml/js/DebugLogger.js (the app) and api-abstraction-layer/src/js/DebugLogger.js
// (Qt.include'd by ApiAbstraction/AliasManager/EndpointBuilder/ConfigLoader); scripts/run-tests.sh
// fails when they differ. The sink below is optional (null = console only), so the abstraction
// layer works without it. Unified Dec 23, 2026 (Claude Generated).
.pragma library

// Debug levels:
// 0 = None (production)
// 1 = Normal (errors, important events)
// 2 = Informative (API calls, provider switches)
// 3 = Verbose (all operations, model fetching)

var currentDebugLevel = 1; // Default to normal logging

// Optional second destination: a function(level, component, message) that stores the line
// (components/LogFile.qml, "Write log file" in Settings). Each scope that holds a copy of this
// file - the QML import and the one Qt.include'd into LLMApi.js - needs its own setSink() call.
// Claude Generated.
var logSink = null;

function setSink(fn) {
    logSink = (typeof fn === 'function') ? fn : null;
}

function _sink(level, component, message) {
    if (logSink) {
        try { logSink(level, component, message); } catch (e) { /* logging must never break the app */ }
    }
}

function setDebugLevel(level) {
    // While the diagnostic log file is on, keep at least "Informative"
    currentDebugLevel = Math.max(logSink ? 2 : 0, Math.min(3, level));
}

// The stored setting ("/SailorAI/debug_level", a string or number) as a level 0-3. 0 (None) is a
// valid level; only a missing or invalid value gives the default 1. (The settings pages used
// "parseInt(value) || 1", which turned 0 into 1.) Claude Generated
function parseDebugLevel(value) {
    var level = parseInt(value, 10);
    if (isNaN(level) || level < 0 || level > 3) return 1;
    return level;
}

function getDebugLevel() {
    return currentDebugLevel;
}

function logError(component, message) {
    if (currentDebugLevel >= 1) {
        console.log("[ERROR] " + component + ": " + message);
        _sink("ERROR", component, message);
    }
}

function logNormal(component, message) {
    if (currentDebugLevel >= 1) {
        console.log("[INFO] " + component + ": " + message);
        _sink("INFO", component, message);
    }
}

function logInfo(component, message) {
    if (currentDebugLevel >= 2) {
        console.log("[DEBUG] " + component + ": " + message);
        _sink("DEBUG", component, message);
    }
}

function logVerbose(component, message) {
    if (currentDebugLevel >= 3) {
        console.log("[VERBOSE] " + component + ": " + message);
        _sink("VERBOSE", component, message);
    }
}

// Convenience functions for common components
function logApi(message) {
    logInfo("LLMApi", message);
}

function logChat(message) {
    logInfo("ChatPage", message);
}

function logSettings(message) {
    logInfo("Settings", message);
}

function logProvider(message) {
    logInfo("Provider", message);
}

function logConversation(message) {
    logInfo("Conversation", message);
}