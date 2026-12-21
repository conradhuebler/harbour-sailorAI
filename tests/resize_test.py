#!/usr/bin/env python3
# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Claude Generated: headless test of the photo resize in ChatPage.resizeImageFile.
#
# Bug it guards against: the resize produced an all-black JPEG (Canvas.drawImage of an Image item),
# and an earlier path (Canvas.loadImage of the full photo) never finished. Both were found only on
# the phone, where the model then "did not see" the photo.
#
# To test the real code and not a copy, the function `resizeImageFile` (and the counter property it
# uses) is cut out of qml/pages/ChatPage.qml at run time and placed into a small harness page that
# imports the real DebugLogger.js and LLMApi.js under the same names. If the function cannot be found,
# or no longer uses the scaled decode + grabToImage + saveToFile procedure, the test fails, so a
# change in ChatPage is noticed here.
#
# Steps: generate a 4000x3000 JPEG with four colour regions (PIL, temp dir, nothing committed),
# run the harness with qml6 -platform offscreen, decode the output with PIL and check:
#   long edge <= 1280, luminance standard deviation > 20, at least 3 dominant colours.
# Negative control: the rejected Canvas.drawImage(Image item) path, whose output the same check must
# flag as broken; skipped with a message if qml6 offscreen does not reproduce the black picture.
#
# Usage: resize_test.py                 run the test (exit 0 = pass, 1 = fail, 77 = skipped)
#        resize_test.py --check FILE    only run the image check on FILE (exit 0 = looks valid)
import base64
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
CHATPAGE = os.path.join(REPO, 'qml', 'pages', 'ChatPage.qml')
MAX_EDGE = 1280
ENV = dict(os.environ, QT_LOGGING_RULES='js.debug=true;qml.debug=true', QT_FORCE_STDERR_LOGGING='1',
           QML_XHR_ALLOW_FILE_READ='1')

try:
    from PIL import Image, ImageStat
except ImportError:
    print('SKIP: python PIL (Pillow) is not installed')
    sys.exit(77)


def make_photo(path):
    """4000x3000 JPEG: red, green, blue and yellow quadrants plus a grey gradient band."""
    w, h = 4000, 3000
    img = Image.new('RGB', (w, h))
    colours = [(220, 30, 30), (30, 200, 40), (30, 40, 220), (230, 220, 30)]
    for q, c in enumerate(colours):
        x0, y0 = (q % 2) * w // 2, (q // 2) * h // 2
        img.paste(c, (x0, y0, x0 + w // 2, y0 + h // 2))
    ramp = Image.new('L', (256, 1))
    ramp.putdata(list(range(256)))
    img.paste(ramp.resize((w, 200)).convert('RGB'), (0, 1400))   # grey gradient band across the middle
    img.save(path, 'JPEG', quality=90)


def check_image(path, label='image'):
    """Return a list of problems; empty when the picture looks like a real, scaled photo."""
    problems = []
    try:
        img = Image.open(path)
        img.load()
    except Exception as e:
        return ['%s: cannot be decoded (%s)' % (label, e)]
    img = img.convert('RGB')
    w, h = img.size
    if max(w, h) > MAX_EDGE:
        problems.append('%s: %dx%d, long edge above %d' % (label, w, h, MAX_EDGE))
    lum_sd = ImageStat.Stat(img.convert('L')).stddev[0]
    if lum_sd <= 20:
        problems.append('%s: luminance standard deviation %.1f <= 20 (black or uniform picture)' % (label, lum_sd))
    small = img.resize((64, 48))
    bins = {}
    raw = small.tobytes()
    for i in range(0, len(raw), 3):
        c = raw[i:i + 3]
        key = tuple(v // 64 for v in c)
        bins[key] = bins.get(key, 0) + 1
    total = 64 * 48
    dominant = [k for k, n in bins.items() if n >= 0.05 * total and k != (0, 0, 0)]
    if len(dominant) < 3:
        problems.append('%s: only %d dominant non-black colours (need >= 3)' % (label, len(dominant)))
    print('  %s: %dx%d, luminance sd %.1f, dominant colours %d' % (label, w, h, lum_sd, len(dominant)))
    return problems


def extract_function(src, name):
    """Text of `function name(...) {...}` in src, braces matched outside strings and comments."""
    m = re.search(r'^[ \t]*function\s+%s\s*\(' % re.escape(name), src, re.M)
    if not m:
        return None
    i = src.index('{', m.end())
    depth, j, n = 0, i, len(src)
    while j < n:
        c = src[j]
        if src.startswith('//', j):
            j = src.index('\n', j); continue
        if src.startswith('/*', j):
            j = src.index('*/', j) + 2; continue
        if c in '"\'`':
            k = j + 1
            while src[k] != c:
                k += 2 if src[k] == '\\' else 1
            j = k + 1; continue
        if c == '{': depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0:
                return src[m.start():j + 1]
        j += 1
    return None


def run_qml(qml_path, timeout=60):
    try:
        p = subprocess.run(['qml6', '-platform', 'offscreen', qml_path], env=ENV, capture_output=True,
                           text=True, timeout=timeout)
        return p.returncode, p.stdout + p.stderr
    except subprocess.TimeoutExpired as e:
        return -1, (e.stdout or '') + (e.stderr or '') + '\nTIMEOUT'


def harness_for_chatpage(tmp, photo_url):
    src = open(CHATPAGE, encoding='utf-8').read()
    fn = extract_function(src, 'resizeImageFile')
    if fn is None:
        return None, 'function resizeImageFile not found in qml/pages/ChatPage.qml'
    # The procedure this test is written for; a different one needs a new look at the test.
    for needle in ('sourceSize', 'grabToImage', 'saveToFile', 'LLMApi.encodeImages', 'Qt.createQmlObject'):
        if needle not in fn:
            return None, 'resizeImageFile no longer uses %s: review tests/resize_test.py' % needle
    counter = re.search(r'^[ \t]*property int _scaledImageCounter:.*$', src, re.M)
    if not counter:
        return None, 'property _scaledImageCounter not found in ChatPage.qml'
    js = 'file://' + os.path.join(REPO, 'qml', 'js')
    qml = '''// generated by tests/resize_test.py
import QtQuick
import "%(js)s/DebugLogger.js" as DebugLogger
import "%(js)s/LLMApi.js" as LLMApi
Item {
    id: page
    width: 200; height: 200
%(counter)s
    // ---- copied verbatim from qml/pages/ChatPage.qml
%(fn)s
    // ----
    // started once the page is in a window, as in the app (grabToImage needs a window)
    Timer { interval: 300; running: true; onTriggered: resizeImageFile("%(url)s", %(edge)d, %(edge)d, function(r) {
        console.log("RESIZE_RESULT " + (r ? ("ok " + r.mimeType + " " + r.data.length) : "null"))
        Qt.quit()
    }) }
    Timer { interval: 45000; running: true; onTriggered: { console.log("RESIZE_TIMEOUT"); Qt.quit() } }
}
''' % {'js': js, 'counter': counter.group(0), 'fn': fn, 'url': photo_url, 'edge': MAX_EDGE}
    path = os.path.join(tmp, 'resize_harness.qml')
    open(path, 'w', encoding='utf-8').write(qml)
    return path, None


CANVAS_QML = '''// generated by tests/resize_test.py: the REJECTED Canvas.drawImage(Image item) path (negative control)
import QtQuick
Item {
    width: 200; height: 200
    Canvas { id: c; width: 1; height: 1; visible: false
        property var item: null
        onPaint: {
            if (!item) return
            var ctx = getContext("2d"); ctx.clearRect(0, 0, width, height)
            ctx.drawImage(item, 0, 0, width, height)
            var u = toDataURL("image/jpeg")
            console.log("B64START" + u.substring(u.indexOf(",") + 1) + "B64END")
            Qt.quit()
        }
    }
    Component.onCompleted: {
        var img = Qt.createQmlObject('import QtQuick 2.0; Image { source: "%(url)s"; cache: false; sourceSize: Qt.size(%(edge)d, %(edge)d) }', this)
        function go() { c.width = img.implicitWidth; c.height = img.implicitHeight; c.item = img; c.requestPaint() }
        if (img.status === Image.Ready) go(); else img.statusChanged.connect(function() { if (img.status === Image.Ready) go() })
    }
    Timer { interval: 30000; running: true; onTriggered: { console.log("CANVAS_TIMEOUT"); Qt.quit() } }
}
'''


def negative_control(tmp, photo_url):
    path = os.path.join(tmp, 'canvas_control.qml')
    open(path, 'w').write(CANVAS_QML % {'url': photo_url, 'edge': MAX_EDGE})
    code, out = run_qml(path)
    m = re.search(r'B64START([A-Za-z0-9+/=]*)B64END', out)
    if not m or len(m.group(1)) < 100:
        print('  SKIP negative control: Canvas path produced no image in qml6 offscreen')
        return
    out_path = os.path.join(tmp, 'canvas_out.jpg')
    open(out_path, 'wb').write(base64.b64decode(m.group(1)))
    problems = check_image(out_path, 'Canvas.drawImage control')
    if problems:
        print('  negative control OK: the check flags the rejected Canvas path (%s)' % problems[0])
    else:
        print('  SKIP negative control: Canvas.drawImage gives a valid picture in qml6 offscreen; the black'
              ' result is specific to the device (Qt 5 / GPU), so it cannot be reproduced here')


def main(argv):
    if argv[:1] == ['--check']:
        problems = check_image(argv[1], os.path.basename(argv[1]))
        for p in problems: print('  FAIL ' + p)
        return 1 if problems else 0
    with tempfile.TemporaryDirectory(prefix='sailorai-resize-') as tmp:
        photo = os.path.join(tmp, 'photo.jpg')
        make_photo(photo)
        url = 'file://' + photo
        harness, err = harness_for_chatpage(tmp, url)
        if err:
            print('  FAIL ' + err); return 1
        code, out = run_qml(harness)
        m = re.search(r'RESIZE_RESULT (.*)', out)
        if not m or not m.group(1).startswith('ok'):
            print('  FAIL resizeImageFile gave no result (%s)' % (m.group(1) if m else 'no RESIZE_RESULT line'))
            print('\n'.join('    ' + l for l in out.splitlines()[-15:]))
            return 1
        outs = [os.path.join(tmp, f) for f in os.listdir(tmp) if f.startswith('sailorAI_scaled_')]
        if len(outs) != 1:
            print('  FAIL expected one sailorAI_scaled_*.jpg next to the photo, found %d' % len(outs)); return 1
        problems = check_image(outs[0], 'ChatPage.resizeImageFile output')
        print('  encodeImages result: ' + m.group(1))
        for p in problems: print('  FAIL ' + p)
        negative_control(tmp, url)
        return 1 if problems else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
