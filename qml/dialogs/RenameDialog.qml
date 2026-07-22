import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog
    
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
    
    canAccept: textField.text.trim().length > 0
}