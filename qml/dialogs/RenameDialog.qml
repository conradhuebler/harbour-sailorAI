import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All
    
    property string originalName: ""
    property alias newName: textField.text
    // Overridable so the dialog can be reused (e.g. renaming a task). The existing string
    // stays the default, so its de/fr/fi translations are untouched. Claude Generated
    property string headerTitle: qsTr("Rename Conversation")
    
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height
        
        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge
            
            DialogHeader {
                title: headerTitle
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge

                TextField {
                    id: textField
                    width: parent.width
                    label: qsTr("Conversation name")
                    text: originalName
                    placeholderText: qsTr("Enter new name")
                
                    Component.onCompleted: {
                        selectAll()
                        forceActiveFocus()
                    }
                }
            }
        }
    }
    
    canAccept: textField.text.trim().length > 0
}