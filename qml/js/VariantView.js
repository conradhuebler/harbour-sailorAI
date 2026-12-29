// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Paging through the variants of an answer that is not the last one of its chat (docs/CHAT_MODEL.md
// "Viewing a variant"): only what one chat page shows, nothing is stored. views maps the id of the
// active answer to the row (as from loadMessages) shown in its bubble instead. Claude Generated
.pragma library

// The row shown instead of the active answer, or null. The last answer has no view: its arrows
// switch the active variant. Claude Generated
function viewed(views, activeId, isLast) {
    return (!isLast && activeId > 0 && views && views[String(activeId)]) || null;
}

// The id step places after shownId in ids (oldest first), 0 = there is none. Claude Generated
function neighbour(ids, shownId, step) {
    for (var i = 0; i < ids.length; i++) if (Number(ids[i]) === Number(shownId)) return Number(ids[i + step]) || 0;
    return 0;
}

// A copy of views with this row shown for activeId; without a row, or with the active answer
// itself, the entry goes. A copy, so that bindings notice it. Claude Generated
function withView(views, activeId, row) {
    var out = {};
    for (var key in views) if (key !== String(activeId)) out[key] = views[key];
    if (row && Number(row.id) !== Number(activeId)) out[String(activeId)] = row;
    return out;
}
