import QtQuick 2.0
import Sailfish.Silica 1.0

Dialog {
    id: dialog

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All
    
    property var conversationList
    property int currentId: -1
    
    signal conversationSelected(int id)
    signal newConversation()
    
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height
        
        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge
            
            DialogHeader {
                title: qsTr("Conversations")
            }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge

                Button {
                    text: qsTr("New Conversation")
                    anchors.horizontalCenter: parent.horizontalCenter
                    onClicked: {
                        newConversation()
                        pageStack.pop()
                    }
                }
            
                ListView {
                    width: parent.width
                    height: Math.min(400, conversationList ? conversationList.count * Theme.itemSizeMedium : 0)
                    model: conversationList
                    delegate: ListItem {
                        highlighted: model.id === currentId
                    
                        onClicked: {
                            conversationSelected(model.id)
                            pageStack.pop()
                        }
                    
                        Label {
                            text: qsTr("Conversation %1").arg(model.id)
                            anchors.left: parent.left
                            anchors.leftMargin: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            color: parent.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                    
                        menu: ContextMenu {
                            MenuItem {
                                text: qsTr("Rename")
                                onClicked: {
                                    var renameDialog = pageStack.push(Qt.resolvedUrl("RenameDialog.qml"), {
                                        "originalName": model.name || qsTr("Conversation %1").arg(model.id)
                                    })
                                    renameDialog.accepted.connect(function() {
                                        // Rename conversation in database
                                        console.log("Rename not implemented yet")
                                    })
                                }
                            }
                            MenuItem {
                                text: qsTr("Delete")
                                onClicked: {
                                    console.log("Delete not implemented yet")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    canAccept: false
}