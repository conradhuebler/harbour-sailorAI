// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Claude Generated: self-test fixture for tests/dupscan.py. Same names in DIFFERENT scopes, which is
// legal QML; dupscan.py must report 0 duplicates here (no false positives).
import QtQuick 2.0

Item {
    id: root
    property bool isGenerating: false
    property var handlers: ({ onIsGeneratingChanged: 1, onClicked: 2, id: 3 })
    property var re: /function dup\(/g
    property string text: "function dup() {} onIsGeneratingChanged: id: root"
    onIsGeneratingChanged: {
        var o = { onIsGeneratingChanged: function() {}, id: "x" }
        function local() { return 1 }
        var p = { local: local }
        if (o.id / 2 > 1) console.log(`id: root ${o.id}`)
    }
    function dup() { function inner() {} return 1 }

    Item {
        property bool isGenerating: true
        onIsGeneratingChanged: console.log("sibling A")
        function dup() { return 2 }
    }
    Item {
        property bool isGenerating: true
        onIsGeneratingChanged: console.log("sibling B")
        function dup() { return 3 }
        anchors { left: parent.left; right: parent.right }
    }
    states: [
        State { name: "a"; PropertyChanges { target: root; opacity: 1 } },
        State { name: "b"; PropertyChanges { target: root; opacity: 0 } }
    ]
    ListView {
        delegate: Item { id: row; Component.onCompleted: console.log(row) }
    }
    Component {
        id: other
        Item { id: row; Component.onCompleted: console.log(row) }
    }
    Behavior on opacity { NumberAnimation { duration: 100 } }
    width: isGenerating
           ? 10
           : 20
}
