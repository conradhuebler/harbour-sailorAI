// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: selection of common context window sizes. Choosing one only reports the
// value (presetChosen); the caller puts it into its number field, which stays editable for any
// other value. The combo shows the entry that matches `tokens`, or "Custom" for other numbers.
// 0 means "no own value" and its entry text is given by the caller (Automatic / Provider default).

import QtQuick 2.0
import Sailfish.Silica 1.0

ComboBox {
    id: combo

    // The current value of the caller's number field (0 = none)
    property int tokens: 0
    // Text of the first entry (0 tokens), e.g. "Automatic" or "Provider default"
    property string zeroLabel: qsTr("Automatic")
    // Sizes offered in addition to the first entry (tokens); 8192, 16384 and 32768 are the exact
    // windows local servers are started with
    readonly property var sizes: [8000, 8192, 16000, 16384, 32000, 32768, 64000, 128000, 200000, 256000, 512000, 1000000]
    readonly property var sizeLabels: ["8k", "8192", "16k", "16384", "32k", "32768", "64k", "128k", "200k", "256k", "512k", "1M"]

    signal presetChosen(int tokens)

    function indexFor(n) {
        if (n <= 0) return 0
        var i = sizes.indexOf(n)
        return i >= 0 ? i + 1 : -1
    }

    // Selection only reports; the displayed entry follows `tokens` (also while typing)
    automaticSelection: false
    currentIndex: indexFor(tokens)
    value: currentIndex >= 0 && currentItem ? currentItem.text : qsTr("Custom")

    menu: ContextMenu {
        MenuItem { text: combo.zeroLabel }
        MenuItem { text: combo.sizeLabels[0] }
        MenuItem { text: combo.sizeLabels[1] }
        MenuItem { text: combo.sizeLabels[2] }
        MenuItem { text: combo.sizeLabels[3] }
        MenuItem { text: combo.sizeLabels[4] }
        MenuItem { text: combo.sizeLabels[5] }
        MenuItem { text: combo.sizeLabels[6] }
        MenuItem { text: combo.sizeLabels[7] }
        MenuItem { text: combo.sizeLabels[8] }
        MenuItem { text: combo.sizeLabels[9] }
        MenuItem { text: combo.sizeLabels[10] }
        MenuItem { text: combo.sizeLabels[11] }
    }

    Connections {
        target: combo.menu
        onActivated: combo.presetChosen(index === 0 ? 0 : combo.sizes[index - 1])
    }
}
