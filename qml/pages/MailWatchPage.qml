// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// Settings -> Notifications -> Mail watch (docs/ASSISTANT.md "Notifications", levels 2 and 3):
// the switch, the watched accounts, sender rules and subject words, "Check now" (counts the
// newest mails that match, without notifying), and the optional rating by a model with its
// warning, model, description, daily limit and counter. The check itself runs in
// components/MailWatcher.qml. Read only: nothing is sent to the mail service. Claude Generated.

import QtQuick 2.0
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/MailWatch.js" as MailWatch
import "../js/LLMApi.js" as LLMApi
import "../js/DebugLogger.js" as DebugLogger

Page {
    id: page

    // Claude Generated: every page follows the device orientation (CLAUDE.md "Orientation")
    allowedOrientations: Orientation.All

    ConfigurationValue { id: mailConfig; key: "/SailorAI/mailwatch_enabled"; defaultValue: false }
    ConfigurationValue { id: accountsConfig; key: "/SailorAI/mailwatch_accounts"; defaultValue: "" }   // "" = all
    ConfigurationValue { id: sendersConfig; key: "/SailorAI/mailwatch_senders"; defaultValue: "[]" }
    ConfigurationValue { id: wordsConfig; key: "/SailorAI/mailwatch_words"; defaultValue: "[]" }
    ConfigurationValue { id: rateConfig; key: "/SailorAI/mailwatch_rate_enabled"; defaultValue: false }
    ConfigurationValue { id: rateAliasConfig; key: "/SailorAI/mailwatch_rate_alias"; defaultValue: "" }
    ConfigurationValue { id: rateModelConfig; key: "/SailorAI/mailwatch_rate_model"; defaultValue: "" }
    ConfigurationValue { id: rateImportantConfig; key: "/SailorAI/mailwatch_rate_important"; defaultValue: "" }
    ConfigurationValue { id: rateLimitConfig; key: "/SailorAI/mailwatch_rate_limit"; defaultValue: 50 }
    ConfigurationValue { id: rateStateConfig; key: "/SailorAI/mailwatch_rate_state"; defaultValue: "{}" }

    function isOn(v) { return v === true || v === "true" }

    readonly property var senders: MailWatch.normalizeRules(MailWatch.parseJson(sendersConfig.value, []))
    readonly property var words: MailWatch.normalizeRules(MailWatch.parseJson(wordsConfig.value, []))
    readonly property bool modelChosen: String(rateAliasConfig.value || "") !== "" && String(rateModelConfig.value || "") !== ""
    readonly property int ratedToday: MailWatch.normalizeRateState(rateStateConfig.value, MailWatch.isoDay(new Date())).count
    readonly property int rateLimit: {
        var l = parseInt(rateLimitConfig.value, 10)
        return MailWatch.RATE_LIMIT_CHOICES.indexOf(l) >= 0 ? l : MailWatch.RATE_LIMIT_DEFAULT
    }

    // [{ id, name, address }]; the mail store loads asynchronously, so it is read again a few times
    property var accounts: []
    property string checkResult: ""
    property bool checking: false

    function loadAccounts() {
        if (!mailLoader.item) return
        accounts = mailLoader.item.accountList().map(function(a) { return { id: a.id, name: a.name, address: a.address } })
    }

    function accountWatched(id) {
        var stored = MailWatch.parseJson(accountsConfig.value, null)
        return !Array.isArray(stored) || stored.indexOf(id) !== -1
    }

    function setAccountWatched(id, on) {
        var stored = MailWatch.parseJson(accountsConfig.value, null)
        if (!Array.isArray(stored)) stored = accounts.map(function(a) { return a.id })   // "all" made explicit
        stored = stored.filter(function(x) { return x !== id })
        if (on) stored.push(id)
        accountsConfig.value = JSON.stringify(stored)
    }

    function addRule(config, text) {
        var list = MailWatch.normalizeRules(MailWatch.parseJson(config.value, []).concat([text]))
        config.value = JSON.stringify(list)
    }

    function removeRule(config, text) {
        var list = MailWatch.normalizeRules(MailWatch.parseJson(config.value, [])).filter(function(r) { return r !== text })
        config.value = JSON.stringify(list)
    }

    // Counts how many of the newest inbox mails of the watched accounts match the rules (read or
    // unread, old or new). Notifies nothing and changes no state.
    function checkNow() {
        if (!mailLoader.item || checking) return
        var ids = accounts.filter(function(a) { return accountWatched(a.id) }).map(function(a) { return a.id })
        if (ids.length === 0) { checkResult = qsTr("No account is watched."); return }
        checking = true
        checkResult = ""
        var total = 0
        var hits = 0
        var next = function(i) {
            if (i >= ids.length) {
                page.checking = false
                page.checkResult = qsTr("%1 of the newest %2 mails match your rules.").arg(hits).arg(total)
                DebugLogger.logInfo("MailWatch", "check now: " + hits + " of " + total + " match")
                return
            }
            mailLoader.item.list(ids[i], MailWatch.MAIL_ROWS_PER_ACCOUNT, false, function(rows, error) {
                var own = (rows || []).filter(function(r) { return Number(r.account) === Number(ids[i]) })
                total += own.length
                for (var k = 0; k < own.length; k++) if (MailWatch.matchMail(own[k], page.senders, page.words) !== "") hits++
                next(i + 1)
            })
        }
        next(0)
    }

    Loader {
        id: mailLoader
        source: "../components/MailAccess.qml"
        onLoaded: page.loadAccounts()
    }
    Timer {
        // the account list fills in asynchronously
        interval: 1000
        repeat: true
        running: page.accounts.length === 0 && mailLoader.status === Loader.Ready
        property int tries: 0
        onTriggered: { tries++; page.loadAccounts(); if (tries >= 8) stop() }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader { title: qsTr("Mail watch") }

            // Claude Generated: landscape: the form keeps a readable width, centred; the header
            // stays full width (CLAUDE.md "Orientation")
            Column {
                width: Math.min(parent.width, app.contentMaxWidth)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingSmall

                TextSwitch {
                    id: watchSwitch
                    text: qsTr("Watch new mail")
                    description: qsTr("A notification for new unread mail from the senders or with the words below. Reads only the mail already on the phone; nothing is sent anywhere.")
                    checked: isOn(mailConfig.value)
                    onClicked: mailConfig.value = checked
                }

                SectionHeader { text: qsTr("Accounts") }

                Label {
                    visible: page.accounts.length === 0
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("No mail account found (yet).")
                }

                Repeater {
                    model: page.accounts
                    TextSwitch {
                        text: modelData.name || modelData.address
                        description: modelData.address
                        checked: page.accountWatched(modelData.id) && accountsConfig.value !== undefined
                        onClicked: page.setAccountWatched(modelData.id, checked)
                    }
                }

                SectionHeader { text: qsTr("Senders") }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("A full address, @domain or part of a name. Upper and lower case do not matter.")
                }

                Repeater {
                    model: page.senders
                    ListItem {
                        contentHeight: Theme.itemSizeSmall
                        Label {
                            x: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 2 * Theme.horizontalPageMargin - Theme.iconSizeMedium
                            truncationMode: TruncationMode.Fade
                            text: modelData
                        }
                        IconButton {
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            icon.source: "image://theme/icon-m-remove"
                            onClicked: page.removeRule(sendersConfig, modelData)
                        }
                    }
                }

                TextField {
                    id: senderField
                    width: parent.width
                    label: qsTr("Add a sender")
                    placeholderText: qsTr("e.g. boss@example.org or @example.org")
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhEmailCharactersOnly
                    EnterKey.iconSource: "image://theme/icon-m-add"
                    EnterKey.enabled: text.trim().length > 0
                    EnterKey.onClicked: { page.addRule(sendersConfig, text); text = "" }
                }

                SectionHeader { text: qsTr("Words in the subject") }

                Repeater {
                    model: page.words
                    ListItem {
                        contentHeight: Theme.itemSizeSmall
                        Label {
                            x: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 2 * Theme.horizontalPageMargin - Theme.iconSizeMedium
                            truncationMode: TruncationMode.Fade
                            text: modelData
                        }
                        IconButton {
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.horizontalPageMargin
                            anchors.verticalCenter: parent.verticalCenter
                            icon.source: "image://theme/icon-m-remove"
                            onClicked: page.removeRule(wordsConfig, modelData)
                        }
                    }
                }

                TextField {
                    id: wordField
                    width: parent.width
                    label: qsTr("Add a word")
                    placeholderText: qsTr("e.g. invoice")
                    inputMethodHints: Qt.ImhNoAutoUppercase
                    EnterKey.iconSource: "image://theme/icon-m-add"
                    EnterKey.enabled: text.trim().length > 0
                    EnterKey.onClicked: { page.addRule(wordsConfig, text); text = "" }
                }

                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: page.checking ? qsTr("Checking...") : qsTr("Check now")
                    enabled: !page.checking && page.accounts.length > 0
                    onClicked: page.checkNow()
                }

                Label {
                    visible: page.checkResult !== ""
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                    text: page.checkResult
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("Counts matches among the newest mails without notifying. Only mail that arrives after switching on is notified.")
                }

                SectionHeader { text: qsTr("Rating by a model") }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.highlightColor
                    text: qsTr("Sender, subject and a short preview of new mail are sent to the AI provider of the model you choose below. The full text is never sent.")
                }

                ValueButton {
                    width: parent.width
                    label: qsTr("Model")
                    value: {
                        if (!page.modelChosen) return qsTr("None")
                        var alias = LLMApi.getProviderAlias(rateAliasConfig.value)
                        return (alias ? alias.name : rateAliasConfig.value) + " · " + rateModelConfig.value
                    }
                    onClicked: {
                        var picker = pageStack.push(Qt.resolvedUrl("ModelPickerPage.qml"), {
                            "headerTitle": qsTr("Model for rating mail"),
                            "mode": "pick",
                            "selectedAliasId": rateAliasConfig.value,
                            "selectedModel": rateModelConfig.value
                        })
                        picker.modelSelected.connect(function(aliasId, model) {
                            rateAliasConfig.value = aliasId
                            rateModelConfig.value = model
                            DebugLogger.logInfo("MailWatch", "rating model chosen")
                        })
                    }
                }

                TextSwitch {
                    text: qsTr("Let the model rate new mail")
                    description: !page.modelChosen ? qsTr("Choose a model first.")
                                 : !watchSwitch.checked ? qsTr("Switch on the mail watch first.")
                                 : qsTr("New mail that matches no rule is rated; a notification comes only for mail the model finds important.")
                    enabled: page.modelChosen && watchSwitch.checked
                    checked: isOn(rateConfig.value) && page.modelChosen
                    onClicked: rateConfig.value = checked
                }

                TextArea {
                    id: importantArea
                    width: parent.width
                    label: qsTr("What is important to me")
                    placeholderText: qsTr("What is important to me")
                    // Set once (not bound), so typing is not overwritten by the stored value
                    Component.onCompleted: text = String(rateImportantConfig.value || "") !== "" ? rateImportantConfig.value
                                                                                               : page.defaultImportance()
                    // Stored while typing (also when the page is left with the keyboard open);
                    // the default text is stored as "" so a later default change applies
                    onTextChanged: {
                        var t = text.trim()
                        var v = (t === page.defaultImportance()) ? "" : t.substring(0, 600)
                        if (v !== String(rateImportantConfig.value || "")) rateImportantConfig.value = v
                    }
                }

                ComboBox {
                    label: qsTr("Daily limit")
                    width: parent.width
                    description: qsTr("At most this many mails a day are sent for rating, 10 per request.")
                    currentIndex: Math.max(0, MailWatch.RATE_LIMIT_CHOICES.indexOf(page.rateLimit))
                    menu: ContextMenu {
                        Repeater {
                            model: MailWatch.RATE_LIMIT_CHOICES
                            MenuItem {
                                text: qsTr("%n mail(s)", "", modelData)
                                onClicked: rateLimitConfig.value = modelData
                            }
                        }
                    }
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.secondaryHighlightColor
                    text: qsTr("Rated today: %1 of %2").arg(page.ratedToday).arg(page.rateLimit)
                }

                Label {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: qsTr("The model runs without tools and can only mark a mail as important. Each mail is rated once; after an error the app waits 30 minutes. Requests are billed by the provider like any other.")
                }

                Item { width: parent.width; height: Theme.paddingLarge }
            }
        }

        VerticalScrollDecorator {}
    }

    // Same text as MailWatcher.defaultImportance (used when nothing was typed)
    function defaultImportance() {
        return qsTr("Mails from real people (not newsletters or advertising) that ask me something or need an answer or action from me, and mails about appointments, deadlines, bills or travel.")
    }
}
