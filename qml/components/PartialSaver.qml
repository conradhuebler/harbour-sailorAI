// Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
// PartialSaver.qml: stores an answer while it is written (docs/CHAT_MODEL.md "Answers being
// written"), so that an app that is closed or killed meanwhile loses at most the last seconds.
// The first write inserts the message (partial = 1) and links it to the chat, later ones update it,
// finish() completes the same row. At most one write per `interval`. Claude Generated
import QtQuick 2.0

QtObject {
    id: saver

    property var database: null
    // function() -> { message, thinking }: the answer as it is now
    property var current: null
    property int interval: 3000

    property int conversationId: 0
    property int position: 0        // > 0: a further variant of the answer at this position
    property int previousId: 0      // ... and the variant that was shown before
    property string provider: ""
    property string model: ""
    property int messageId: 0       // the stored row, 0 = none yet
    property bool active: false
    property bool dirty: false
    property double lastWrite: 0
    property int writes: 0          // of this answer, for the log and the test

    // Emitted after the first write (the message has an id now)
    signal stored(int messageId)

    property Timer timer: Timer { onTriggered: saver.write() }

    function begin(conversation, atPosition, previousVariant, providerAlias, modelName) {
        timer.stop()
        conversationId = conversation > 0 ? conversation : 0
        position = atPosition > 0 ? atPosition : 0
        previousId = previousVariant > 0 ? previousVariant : 0
        provider = providerAlias || ""
        model = modelName || ""
        messageId = 0
        writes = 0
        dirty = false
        lastWrite = Date.now()   // the first write comes one interval after the start, not at once
        active = conversationId > 0
    }

    // The answer has changed. Cheap: called for every piece of the stream
    function changed() {
        if (!active) return
        dirty = true
        if (timer.running) return
        timer.interval = Math.max(1, interval - (Date.now() - lastWrite))
        timer.start()
    }

    // A round of the tool loop is over: stored at once, unless the last write was less than an
    // interval ago (then the timer runs and stores it)
    function roundEnded() {
        if (active && dirty && Date.now() - lastWrite >= interval) write()
    }

    function write() {
        timer.stop()
        if (!active || !dirty) return
        var now = current()
        // Nothing to read yet: no row that would have to be taken back
        if (!messageId && !/\S/.test(now.message) && !/\S/.test(now.thinking)) return
        lastWrite = Date.now()
        dirty = false
        writes++
        if (messageId > 0) {
            database.updateMessage(messageId, now.message, now.thinking, 1)
            return
        }
        var id = _insert(now.message, now.thinking, 1)
        if (id > 0) { messageId = id; stored(id) }
    }

    function _insert(message, thinking, partial) {
        return database.saveMessage(conversationId, "bot", message, provider, model, null, "", thinking,
                                    { position: position, partial: partial })
    }

    // The answer is complete (or was stopped, or ended with an error): the final text. Returns the
    // message's id, -1 when it could not be stored
    function finish(message, thinking) {
        timer.stop()
        if (!active) return -1
        active = false
        var id = messageId
        if (id > 0) { if (!database.updateMessage(id, message, thinking, 0)) id = -1 }
        else id = _insert(message, thinking, 0)
        messageId = 0
        return id
    }

    // The answer came to nothing: its row is taken back, the variant before it is shown again
    function discard() {
        timer.stop()
        if (messageId > 0) database.dropVariant(conversationId, messageId, previousId)
        messageId = 0
        active = false
    }
}
