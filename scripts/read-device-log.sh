#!/bin/bash
# Claude Generated
# Prints the newest lines of SailorAI's diagnostic log from the phone (Settings → Write log file).
# Usage: scripts/read-device-log.sh [lines=200] [host=defaultuser@192.168.178.97]
N="${1:-200}"
HOST="${2:-defaultuser@192.168.178.97}"
ssh "$HOST" "python3 -I - $N" <<'PY'
import glob, os, sqlite3, sys
n = int(sys.argv[1])
base = os.path.expanduser("~/.local/share/harbour/harbour-sailorAI/QML/OfflineStorage/Databases/")
for ini in glob.glob(base + "*.ini"):
    if "Name=SailorAILog" in open(ini).read():
        db = sqlite3.connect("file:" + ini[:-4] + ".sqlite?mode=ro", uri=True)
        rows = db.execute("SELECT ts, level, tag, msg FROM log ORDER BY id DESC LIMIT ?", (n,)).fetchall()
        for ts, level, tag, msg in reversed(rows):
            print(ts[11:23], level, tag + ":", msg)
        break
else:
    print("no log database found (is 'Write log file' on?)")
PY
