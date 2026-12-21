#!/usr/bin/env python3
# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Claude Generated: translation gate (see CLAUDE.md "Translation Support").
#
# Fails when
#   - a translations/*.ts file is no longer valid XML (a broken file silently drops every
#     translation of the build),
#   - de/fr/fi contain type="unfinished" entries,
#   - qsTr() strings in qml/ are missing from the .ts files: lupdate6 is run on TEMP copies of the
#     .ts files (the real files are never touched) and must report "0 new".
# Exit 0 = pass, 1 = fail.
import os
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TR = os.path.join(REPO, 'translations')
NAME = 'harbour-sailorAI'
LANGS = ['de', 'fr', 'fi']


def main():
    fails = 0
    files = [os.path.join(TR, NAME + '.ts')] + [os.path.join(TR, '%s-%s.ts' % (NAME, l)) for l in LANGS]
    for p in files:
        try:
            root = ET.parse(p).getroot()
            n = len(root.findall('.//message'))
            print('  %s: valid XML, %d messages' % (os.path.basename(p), n))
        except (ET.ParseError, OSError) as e:
            fails += 1
            print('  FAIL %s does not parse: %s' % (os.path.basename(p), e))
    for p in files[1:]:
        text = open(p, encoding='utf-8').read()
        unfinished = text.count('type="unfinished"')
        if unfinished:
            fails += 1
            print('  FAIL %s: %d type="unfinished" entries' % (os.path.basename(p), unfinished))
    lupdate = shutil.which('lupdate6') or shutil.which('lupdate-qt5') or shutil.which('lupdate')
    if not lupdate:
        print('  WARN lupdate not found: missing source strings not checked')
    else:
        with tempfile.TemporaryDirectory(prefix='sailorai-ts-') as tmp:
            copies = []
            for p in files:
                q = os.path.join(tmp, os.path.basename(p))
                shutil.copy(p, q)
                copies.append(q)
            r = subprocess.run([lupdate, '-locations', 'none', '-recursive', 'qml', '-ts'] + copies,
                               cwd=REPO, capture_output=True, text=True)
            out = r.stdout + r.stderr
            counts = re.findall(r'Found (\d+) source text\(s\) \((\d+) new and (\d+) already existing\)', out)
            if r.returncode != 0 or len(counts) != len(copies):
                fails += 1
                print('  FAIL lupdate did not run cleanly (exit %d):\n%s' % (r.returncode, out[-1500:]))
            else:
                new = max(int(c[1]) for c in counts)
                print('  lupdate (temp copies): %s source texts, %d new' % (counts[0][0], new))
                if new:
                    fails += 1
                    print('  FAIL %d qsTr() string(s) in qml/ are not in the .ts files: run the lupdate workflow'
                          ' of CLAUDE.md and translate them' % new)
                    for q in copies[1:2]:
                        t = open(q, encoding='utf-8').read()
                        missing = re.findall(r'<source>(.*?)</source>\s*<translation type="unfinished">', t, re.S)
                        for s in missing[:20]:
                            print('    new: ' + s.replace('\n', ' ')[:100])
    return 1 if fails else 0


if __name__ == '__main__':
    sys.exit(main())
