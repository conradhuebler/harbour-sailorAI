#!/usr/bin/env python3
# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Claude Generated: static orientation check (CLAUDE.md "Orientation"). Nothing visual is tested.
#
# A Silica Page is portrait-only unless it sets allowedOrientations itself (the application
# window's value only restricts). So a page that forgets the line turns the whole screen back to
# portrait when it is pushed from a landscape page. The check fails when
#   - a Page or Dialog (root object, or one declared inline such as "Component { Page { ... } }")
#     in qml/ does not set allowedOrientations, or
#   - a file other than the two camera pages restricts it (anything but Orientation.All), or
#   - one of the two camera pages is no longer portrait-only (their preview does not rotate).
# Vendored code (qml/modules) and the cover are skipped. Types from the system (picker pages
# pushed by name, FolderPickerPage) are not checked; they bring their own setting.
#
# Usage: orientation_check.py [qml dir]      exit 0 = clean, 1 = findings
import os
import re
import sys

PORTRAIT_ONLY = {"CameraCapturePage.qml", "NextcloudQrScanPage.qml"}
# object types that are pages and whose orientation the app has to set itself
PAGE_TYPES = ("Page", "Dialog", "DatePickerDialog", "TimePickerDialog")
OPEN_RE = re.compile(r"(?<![\w.])(%s)\s*\{" % "|".join(PAGE_TYPES))
SET_RE = re.compile(r"(?<![\w.])allowedOrientations\s*:\s*([^\n;}]+)")


def strip_comments(text):
    """Blank out // and /* */ comments and string contents, keeping every offset and line break."""
    out = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if text.startswith("//", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i))
            i = j
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2)
            j = n if j < 0 else j + 2
            out.append(re.sub(r"[^\n]", " ", text[i:j]))
            i = j
        elif c in "\"'":
            j = i + 1
            while j < n and text[j] != c and text[j] != "\n":
                j += 2 if text[j] == "\\" else 1
            j = min(j + 1, n)
            out.append(c + " " * (j - i - 2) + (c if j - i >= 2 else ""))
            i = j
        else:
            out.append(c)
            i += 1
    return "".join(out)


def block_end(text, open_brace):
    depth = 0
    for i in range(open_brace, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return i
    return len(text)


def own_members(text, start, end):
    """The text of one object without the bodies of its child objects and functions."""
    out, depth = [], 0
    for ch in text[start + 1:end]:
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
        elif depth == 0:
            out.append(ch)
    return "".join(out)


def check_file(path):
    findings = []
    name = os.path.basename(path)
    text = strip_comments(open(path, encoding="utf-8").read())
    for m in OPEN_RE.finditer(text):
        line = text.count("\n", 0, m.start()) + 1
        brace = m.end() - 1
        members = own_members(text, brace, block_end(text, brace))
        s = SET_RE.search(members)
        root = text[:m.start()].count("{") == 0
        if name in PORTRAIT_ONLY and root:
            if not s or s.group(1).strip() != "Orientation.Portrait":
                findings.append("%s:%d: %s must stay 'allowedOrientations: Orientation.Portrait' (camera preview)"
                                % (path, line, name))
            continue
        if name in PORTRAIT_ONLY:
            continue   # a picker opened from a portrait-only camera page
        if not s:
            findings.append("%s:%d: %s without allowedOrientations (a Silica page is portrait-only by default); "
                            "add 'allowedOrientations: Orientation.All'" % (path, line, m.group(1)))
        elif s.group(1).strip() != "Orientation.All":
            findings.append("%s:%d: %s restricts the orientation ('%s'); only %s may"
                            % (path, line, m.group(1), s.group(1).strip(), " and ".join(sorted(PORTRAIT_ONLY))))
    return findings


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "qml"
    files, findings = 0, []
    for d, dirs, names in os.walk(root):
        rel = os.path.relpath(d, root).split(os.sep)
        if rel[0] in ("modules", "cover"):
            dirs[:] = []
            continue
        for n in sorted(names):
            if n.endswith(".qml"):
                files += 1
                findings += check_file(os.path.join(d, n))
    for f in findings:
        print(f)
    print("orientation: %d files, %d finding(s)" % (files, len(findings)))
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
