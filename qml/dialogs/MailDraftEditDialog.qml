// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// "Edit" on a mail draft card (harbour-sailorAI.qml editProposal → _editMailDraftProposal): To, Cc,
// subject and text of the proposed draft. Save only changes the proposal (it is pending again); the
// card's "Save draft" writes it into the Drafts folder of the account. The account stays the one of
// the proposal. "Open in Mail" (the system composer, mailto:) and "Copy" hand the current text over;
// the app sends nothing. The checks are MailTools.js mailDraftCheck, the same as the tool and the
// tap on "Save draft". Claude Generated (Dec 23, 2026).

import QtQuick 2.0
import Sailfish.Silica 1.0
import "../js/LLMApi.js" as LLMApi

Dialog {
    id: dialog

    // every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    property alias toText: toField.text
    property alias ccText: ccField.text
    property alias subject: subjectField.text
    property alias body: bodyField.text
    property string accountName: ""
    property string original: ""   // "sender · subject · date" of the mail replied to, or ""

    // { to, cc, subject, body } as the dialog shows them
    function fields() {
        return { to: toField.text, cc: ccField.text, subject: subjectField.text, body: bodyField.text }
    }
    readonly property var check: LLMApi.mailDraftCheck(fields())

    canAccept: check.ok

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width

            DialogHeader {
                title: qsTr("Mail draft")
                acceptText: qsTr("Save")
                cancelText: qsTr("Cancel")
            }

            // landscape: the form keeps a readable width, centred (CLAUDE.md "Orientation")
            Column {
                id: form
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingSmall

                Label {
                    visible: dialog.accountName !== ""
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                    text: qsTr("From the account: %1").arg(dialog.accountName)
                }
                Label {
                    visible: dialog.original !== ""
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                    text: qsTr("Reply to: %1").arg(dialog.original)
                }

                TextField {
                    id: toField
                    width: parent.width
                    label: qsTr("To (separate addresses with commas)")
                    placeholderText: qsTr("To")
                    inputMethodHints: Qt.ImhEmailCharactersOnly | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                    EnterKey.iconSource: "image://theme/icon-m-enter-next"
                    EnterKey.onClicked: ccField.focus = true
                }
                TextField {
                    id: ccField
                    width: parent.width
                    label: qsTr("Cc (optional)")
                    placeholderText: qsTr("Cc")
                    inputMethodHints: Qt.ImhEmailCharactersOnly | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                    EnterKey.iconSource: "image://theme/icon-m-enter-next"
                    EnterKey.onClicked: subjectField.focus = true
                }
                TextField {
                    id: subjectField
                    width: parent.width
                    label: qsTr("Subject")
                    placeholderText: qsTr("Subject")
                    EnterKey.iconSource: "image://theme/icon-m-enter-next"
                    EnterKey.onClicked: bodyField.focus = true
                }
                TextArea {
                    id: bodyField
                    width: parent.width
                    label: qsTr("%1 of %2 characters").arg(text.length).arg(LLMApi.MAIL_DRAFT_MAX_BODY)
                    placeholderText: qsTr("Text")
                    color: text.length > LLMApi.MAIL_DRAFT_MAX_BODY ? Theme.errorColor : Theme.primaryColor
                }

                // Why Save is disabled (the English check text is not shown; one translated line per rule)
                Label {
                    visible: !dialog.check.ok
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.errorColor
                    text: qsTr("Needs at least one valid address in To, at most %1 recipients, a subject of at most %2 characters and a text of at most %3 characters.")
                          .arg(LLMApi.MAIL_DRAFT_MAX_RECIPIENTS).arg(LLMApi.MAIL_DRAFT_MAX_SUBJECT).arg(LLMApi.MAIL_DRAFT_MAX_BODY)
                }

                // Hand the current text over without saving it here; nothing is sent by the app
                Row {
                    x: Theme.horizontalPageMargin
                    spacing: Theme.paddingMedium
                    Button {
                        width: (form.width - 2 * Theme.horizontalPageMargin - Theme.paddingMedium) / 2
                        height: Theme.itemSizeExtraSmall
                        enabled: dialog.check.ok
                        text: qsTr("Open in Mail")
                        onClicked: app.openMailDraftExternally(dialog.check.draft)
                    }
                    Button {
                        width: (form.width - 2 * Theme.horizontalPageMargin - Theme.paddingMedium) / 2
                        height: Theme.itemSizeExtraSmall
                        text: qsTr("Copy")
                        onClicked: app.copyMailDraft(dialog.fields())
                    }
                }
                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.Wrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("Open in Mail starts a new mail in the Mail app with this text; Copy puts it on the clipboard. Neither changes the card. The app never sends mail.")
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
