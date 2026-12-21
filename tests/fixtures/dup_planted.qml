// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: self-test fixture for tests/dupscan.py. NOT app code: it contains three planted
// duplicates that each made a page fail to load on the device. dupscan.py must report exactly these 3.
import QtQuick 2.0

Item {
    id: page
    property bool isGenerating: false

    function resizeImageFile(url) { return url }
    // (a) duplicate function in the same object
    function resizeImageFile(url) { return url + "x" }

    onIsGeneratingChanged: console.log("first")
    // (b) duplicate change handler in the same object
    onIsGeneratingChanged: { console.log("second") }

    Item {
        id: child
    }
    Item {
        // (c) duplicate id in the same document
        id: child
    }
}
