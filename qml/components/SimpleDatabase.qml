import QtQuick 2.0
import QtQuick.LocalStorage 2.0
import "../js/DebugLogger.js" as DebugLogger
import "../js/TodoReminders.js" as TodoReminders
import "../js/ThinkingText.js" as ThinkingText

QtObject {
    id: simpleDb
    
    property var database: null
    property bool isInitialized: false

    // Emitted after every successful write to the todos table (create, edit, status change,
    // reminder sent), so harbour-sailorAI.qml can re-arm its reminder timer. Claude Generated
    signal todoDataChanged()
    // Emitted after every successful write to the proposals table (new, linked to its message,
    // changed, decided), so chat cards, the "To review" page and the counters refresh. Claude Generated
    signal proposalDataChanged()
    
    function getDatabase() {
        DebugLogger.logVerbose("SimpleDatabase", "getDatabase() called");
        if (!database) {
            try {
                DebugLogger.logInfo("SimpleDatabase", "Opening database connection...");
                database = LocalStorage.openDatabaseSync("SailorAI", "1.0", "SailorAI Database", 1000000);
                DebugLogger.logInfo("SimpleDatabase", "Database connection opened successfully");
                
                // Initialize schema and migrate if needed
                DebugLogger.logInfo("SimpleDatabase", "Starting schema initialization transaction...");
                database.transaction(function(tx) {
                    DebugLogger.logVerbose("SimpleDatabase", "Inside transaction - creating conversations table");
                    tx.executeSql('CREATE TABLE IF NOT EXISTS conversations (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT)');
                    DebugLogger.logVerbose("SimpleDatabase", "Inside transaction - creating messages table");
                    tx.executeSql('CREATE TABLE IF NOT EXISTS messages (id INTEGER PRIMARY KEY AUTOINCREMENT, conversation_id INTEGER, role TEXT, message TEXT, timestamp INTEGER, provider_alias TEXT, model_name TEXT)');
                    
                    // Migration for existing databases - add new columns if they don't exist
                    try {
                        DebugLogger.logVerbose("SimpleDatabase", "Checking for schema migration...");
                        tx.executeSql('ALTER TABLE messages ADD COLUMN provider_alias TEXT');
                        DebugLogger.logInfo("SimpleDatabase", "Added provider_alias column");
                    } catch (e) {
                        DebugLogger.logVerbose("SimpleDatabase", "provider_alias column already exists or error: " + e.toString());
                    }
                    
                    try {
                        tx.executeSql('ALTER TABLE messages ADD COLUMN model_name TEXT');
                        DebugLogger.logInfo("SimpleDatabase", "Added model_name column");
                    } catch (e) {
                        DebugLogger.logVerbose("SimpleDatabase", "model_name column already exists or error: " + e.toString());
                    }

                    try {
                        tx.executeSql('ALTER TABLE messages ADD COLUMN image_paths TEXT');
                        DebugLogger.logInfo("SimpleDatabase", "Added image_paths column");
                    } catch (e) {
                        DebugLogger.logVerbose("SimpleDatabase", "image_paths column already exists or error: " + e.toString());
                    }

                    // Task templates: a named prompt plus its own provider/model, run on
                    // demand. web_search/auto_web_fetch are tri-state INTEGERs
                    // (-1 inherit global, 0 off, 1 on) because "says nothing" has to stay
                    // distinguishable from "explicitly off" in a schema without NOT NULL.
                    // run_count/last_run_at are denormalised so painting the task list
                    // needs no join. - Claude Generated
                    DebugLogger.logVerbose("SimpleDatabase", "Inside transaction - creating tasks table");
                    tx.executeSql('CREATE TABLE IF NOT EXISTS tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, prompt TEXT, provider_alias TEXT, model_name TEXT, web_search INTEGER, auto_web_fetch INTEGER, created_at INTEGER, last_run_at INTEGER, run_count INTEGER)');

                    // Task runs are ordinary conversations tagged with kind='task' so the
                    // whole chat stack (streaming, markdown, web tools, export) is reused.
                    // Both columns are nullable with no default, so every filter MUST use
                    // COALESCE(kind,'chat') - a bare kind <> 'task' is NULL for every
                    // pre-existing row and would hide the entire chat history.
                    // - Claude Generated
                    try {
                        tx.executeSql('ALTER TABLE conversations ADD COLUMN kind TEXT');
                        DebugLogger.logInfo("SimpleDatabase", "Added conversations.kind column");
                    } catch (e) {
                        DebugLogger.logVerbose("SimpleDatabase", "kind column already exists or error: " + e.toString());
                    }

                    try {
                        tx.executeSql('ALTER TABLE conversations ADD COLUMN task_id INTEGER');
                        DebugLogger.logInfo("SimpleDatabase", "Added conversations.task_id column");
                    } catch (e) {
                        DebugLogger.logVerbose("SimpleDatabase", "task_id column already exists or error: " + e.toString());
                    }

                    // Assistant conversations: kind='assistant', one per day, day = 'YYYY-MM-DD'.
                    // Claude Generated
                    try {
                        tx.executeSql('ALTER TABLE conversations ADD COLUMN day TEXT');
                        DebugLogger.logInfo("SimpleDatabase", "Added conversations.day column");
                    } catch (e) {
                        DebugLogger.logVerbose("SimpleDatabase", "day column already exists or error: " + e.toString());
                    }

                    // messages.display: a short text shown instead of the message (a task start shows
                    // "▶ <task name>" while the model gets the full prompt). Claude Generated
                    try {
                        tx.executeSql('ALTER TABLE messages ADD COLUMN display TEXT');
                    } catch (e) {
                        DebugLogger.logVerbose("SimpleDatabase", "messages.display already exists or error: " + e.toString());
                    }

                    // messages.thinking: what the model thought before this answer (NULL = nothing). Only for
                    // reading in the chat and for the export; never sent to a model. Claude Generated
                    try {
                        tx.executeSql('ALTER TABLE messages ADD COLUMN thinking TEXT');
                    } catch (e) {
                        DebugLogger.logVerbose("SimpleDatabase", "messages.thinking already exists or error: " + e.toString());
                    }

                    // Assistant tasks: run in the assistant's day conversation, optionally daily at
                    // `schedule` (HH:MM) while the app runs. last_auto_day = ISO day of the last automatic run.
                    // Claude Generated
                    // background: "Start in the background" (NULL = on for a scheduled assistant task,
                    // js/TaskScheduling.js backgroundOn; decision "A" of Dec 22, 2026)
                    var taskCols = [['assistant', 'INTEGER'], ['schedule', 'TEXT'], ['last_auto_day', 'TEXT'], ['dest', 'TEXT'],
                                    ['background', 'INTEGER']];
                    for (var tc = 0; tc < taskCols.length; tc++) {
                        try {
                            tx.executeSql('ALTER TABLE tasks ADD COLUMN ' + taskCols[tc][0] + ' ' + taskCols[tc][1]);
                        } catch (e) {
                            DebugLogger.logVerbose("SimpleDatabase", "tasks." + taskCols[tc][0] + " already exists or error: " + e.toString());
                        }
                    }

                    // Compaction of long assistant conversations (see docs/ASSISTANT.md): summary of the
                    // older messages, summary_upto = messages.id of the last message it covers,
                    // carry_over = summary of the previous day, carry_day = that day. Claude Generated
                    // folder_access: "Folder access" of a normal chat (FolderTools.js
                    // parseChatFolderAccess; NULL = off). Claude Generated
                    var convCols = [['summary', 'TEXT'], ['summary_upto', 'INTEGER'], ['carry_over', 'TEXT'], ['carry_day', 'TEXT'],
                                    ['folder_access', 'TEXT']];
                    for (var cc = 0; cc < convCols.length; cc++) {
                        try {
                            tx.executeSql('ALTER TABLE conversations ADD COLUMN ' + convCols[cc][0] + ' ' + convCols[cc][1]);
                        } catch (e) {
                            DebugLogger.logVerbose("SimpleDatabase", "conversations." + convCols[cc][0] + " already exists or error: " + e.toString());
                        }
                    }

                    // To-dos (docs/ASSISTANT.md "To-dos"): filled by hand and by the assistant.
                    // status: 'open' | 'proposed' (added by an unattended run, waits for the
                    // user) | 'done'; origin: 'user' | 'assistant'; done_by: NULL | 'user' |
                    // 'assistant' (= the user accepted the assistant's suggestion);
                    // done_proposed: 1 = the assistant suggests "done", only the user's accept
                    // sets status 'done'. due: 'YYYY-MM-DD' or NULL. Times in ms. Claude Generated
                    DebugLogger.logVerbose("SimpleDatabase", "Inside transaction - creating todos table");
                    tx.executeSql('CREATE TABLE IF NOT EXISTS todos (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, notes TEXT, due TEXT, '
                                  + 'status TEXT, origin TEXT, done_by TEXT, done_proposed INTEGER, created_at INTEGER, '
                                  + 'updated_at INTEGER, done_at INTEGER, source TEXT)');
                    tx.executeSql('CREATE INDEX IF NOT EXISTS idx_todos_status ON todos(status)');
                    // Due time and reminder (docs/ASSISTANT.md "To-dos"): due_time 'HH:MM' (24 h) or
                    // NULL, only meaningful with a due date; reminded_at = ms when the reminder for the
                    // current due date+time was sent, reset to NULL when date/time change or the item
                    // is opened again. Claude Generated
                    // conversation_id: the chat whose todo_add made the item; done_conversation_id:
                    // the chat whose todo_done suggested "done" (both NULL = unknown; the action
                    // dashboard shows them as the row's origin). Claude Generated
                    var todoCols = [['due_time', 'TEXT'], ['reminded_at', 'INTEGER'], ['conversation_id', 'INTEGER'], ['done_conversation_id', 'INTEGER']];
                    for (var tdc = 0; tdc < todoCols.length; tdc++) {
                        try {
                            tx.executeSql('ALTER TABLE todos ADD COLUMN ' + todoCols[tdc][0] + ' ' + todoCols[tdc][1]);
                        } catch (e) {
                            DebugLogger.logVerbose("SimpleDatabase", "todos." + todoCols[tdc][0] + " already exists or error: " + e.toString());
                        }
                    }

                    // Proposals (docs/ASSISTANT.md "Action levels and proposal cards"): what the
                    // assistant proposes instead of doing it; the user decides on a card in the chat.
                    // kind: 'event'; payload: JSON (the event + the calendar at proposal time);
                    // status: 'pending' | 'accepted' | 'dismissed' | 'failed'; conversation_id /
                    // message_id: the chat and the bot message the card belongs under (message_id
                    // 0 until that message is saved); result: the card's last line (e.g. "Added
                    // to …" or the failure reason). Times in ms. Claude Generated
                    tx.executeSql('CREATE TABLE IF NOT EXISTS proposals (id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT, payload TEXT, '
                                  + 'status TEXT, conversation_id INTEGER, message_id INTEGER, created_at INTEGER, decided_at INTEGER, result TEXT)');
                    tx.executeSql('CREATE INDEX IF NOT EXISTS idx_proposals_conversation ON proposals(conversation_id)');
                    tx.executeSql('CREATE INDEX IF NOT EXISTS idx_proposals_status ON proposals(status)');

                    // CREATE INDEX IF NOT EXISTS is idempotent, so no try/catch needed.
                    // The messages index is overdue independently of tasks: loadConversations()
                    // runs two correlated subqueries per conversation against it.
                    // - Claude Generated
                    tx.executeSql('CREATE INDEX IF NOT EXISTS idx_messages_conversation ON messages(conversation_id)');
                    tx.executeSql('CREATE INDEX IF NOT EXISTS idx_conversations_task ON conversations(task_id)');

                    DebugLogger.logVerbose("SimpleDatabase", "Transaction operations completed");
                });
                DebugLogger.logInfo("SimpleDatabase", "Schema initialization and migration completed");
                
                isInitialized = true;
                DebugLogger.logNormal("SimpleDatabase", "Database initialized successfully");
            } catch (e) {
                DebugLogger.logError("SimpleDatabase", "Failed to initialize database: " + e.toString());
            }
        } else {
            DebugLogger.logVerbose("SimpleDatabase", "Database already initialized, returning existing connection");
        }
        return database;
    }
    
    // Synchronous operations - no callbacks
    function createConversation(name) {
        try {
            var db = getDatabase();
            var conversationId = 0;
            
            db.transaction(function(tx) {
                var rs = tx.executeSql('INSERT INTO conversations (name) VALUES (?)', [name]);
                conversationId = rs.insertId;
            });
            
            DebugLogger.logInfo("SimpleDatabase", "Created conversation with ID: " + conversationId);
            return conversationId;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to create conversation: " + e.toString());
            return 0;
        }
    }
    
    // The rows of the Chats list: normal chats AND runs of normal tasks (kind='task', shown as
    // ordinary chats with a "Task: <name>" label; task_name = the task's current name). Never
    // in it: assistant days (own tab) and runs of assistant tasks with their own conversation
    // (reached through the Tasks page, as before). One WHERE clause for both queries, so the
    // fallback cannot filter differently. COALESCE, not a bare comparison: kind is NULL for
    // every conversation that existed before this column, and NULL <> 'task' is NULL, not true.
    // The "only task runs" view filter is applied by ChatsTab on these rows.
    // - Claude Generated
    function _chatListWhere() {
        return "WHERE COALESCE(c.kind, 'chat') <> 'assistant' " +
               "AND NOT (COALESCE(c.kind, 'chat') = 'task' AND EXISTS (SELECT 1 FROM tasks t " +
               "WHERE t.id = c.task_id AND t.assistant = 1)) ";
    }

    function _taskNameColumn() {
        return "(SELECT t2.name FROM tasks t2 WHERE t2.id = c.task_id) as task_name ";
    }

    function loadConversations() {
        try {
            var db = getDatabase();
            var conversations = [];
            var taskFilter = _chatListWhere();

            db.readTransaction(function(tx) {
                // Enhanced query with message count, first/last activity, and last used provider/model
                var query = "SELECT c.*, " +
                    "COUNT(m.id) as message_count, " +
                    "MIN(m.timestamp) as first_activity, " +
                    "MAX(m.timestamp) as last_activity, " +
                    "(SELECT m2.provider_alias FROM messages m2 " +
                    "WHERE m2.conversation_id = c.id AND m2.role = 'bot' " +
                    "ORDER BY m2.timestamp DESC LIMIT 1) as last_provider, " +
                    "(SELECT m2.model_name FROM messages m2 " +
                    "WHERE m2.conversation_id = c.id AND m2.role = 'bot' " +
                    "ORDER BY m2.timestamp DESC LIMIT 1) as last_model, " +
                    _taskNameColumn() +
                    "FROM conversations c " +
                    "LEFT JOIN messages m ON c.id = m.conversation_id " +
                    taskFilter +
                    "GROUP BY c.id " +
                    "ORDER BY COALESCE(last_activity, c.id) DESC";
                
                var rs = tx.executeSql(query);
                for (var i = 0; i < rs.rows.length; i++) {
                    var row = rs.rows.item(i);
                    // Ensure we have default values for missing data
                    row.message_count = row.message_count || 0;
                    row.first_activity = row.first_activity || Date.now();
                    row.last_activity = row.last_activity || Date.now();
                    row.last_provider = row.last_provider || null;
                    row.last_model = row.last_model || null;
                    row.task_name = row.task_name || "";
                    conversations.push(row);
                }
            });
            
            DebugLogger.logInfo("SimpleDatabase", "Loaded " + conversations.length + " conversations with metadata");
            return conversations;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to load conversations: " + e.toString());
            // Fallback to simple query if enhanced query fails (same WHERE clause)
            return loadConversationsSimple();
        }
    }

    function loadConversationsSimple() {
        try {
            var db = getDatabase();
            var conversations = [];
            var taskFilter = _chatListWhere();

            db.readTransaction(function(tx) {
                var rs = tx.executeSql('SELECT c.*, ' + _taskNameColumn() + 'FROM conversations c ' + taskFilter + 'ORDER BY c.id DESC');
                for (var i = 0; i < rs.rows.length; i++) {
                    var row = rs.rows.item(i);
                    // Add default metadata for compatibility
                    row.message_count = 0;
                    row.first_activity = Date.now();
                    row.last_activity = Date.now();
                    row.last_provider = null;
                    row.last_model = null;
                    row.task_name = row.task_name || "";
                    conversations.push(row);
                }
            });
            
            DebugLogger.logInfo("SimpleDatabase", "Loaded " + conversations.length + " conversations (simple mode)");
            return conversations;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to load conversations (simple): " + e.toString());
            return [];
        }
    }
    
    // Claude Generated: what the action dashboard needs to name and open the chat a row came
    // from: { id, name, kind ('' = normal chat | 'task' | 'assistant'), day, task_id, task_name }
    // or null when the conversation does not exist (any more).
    function conversationInfo(conversationId) {
        var out = null;
        if (!(conversationId > 0)) return out;
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT c.id, c.name, c.kind, c.day, c.task_id, "
                                       + "(SELECT t.name FROM tasks t WHERE t.id = c.task_id) AS task_name "
                                       + "FROM conversations c WHERE c.id = ?", [conversationId]);
                if (rs.rows.length > 0) {
                    var r = rs.rows.item(0);
                    out = { id: r.id, name: r.name || "", kind: r.kind || "", day: r.day || "",
                            task_id: r.task_id || 0, task_name: r.task_name || "" };
                }
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "conversationInfo failed: " + e.toString());
        }
        return out;
    }

    function deleteConversation(conversationId) {
        try {
            var db = getDatabase();

            db.transaction(function(tx) {
                tx.executeSql('DELETE FROM messages WHERE conversation_id = ?', [conversationId]);
                tx.executeSql('DELETE FROM conversations WHERE id = ?', [conversationId]);
                // Its proposal cards go with it (also open ones: they leave "To review"). Claude Generated
                tx.executeSql('DELETE FROM proposals WHERE conversation_id = ?', [conversationId]);
            });
            proposalDataChanged();

            DebugLogger.logInfo("SimpleDatabase", "Deleted conversation: " + conversationId);
            return true;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to delete conversation: " + e.toString());
            return false;
        }
    }

    // Claude Generated: delete a single message by its database id.
    function deleteMessage(messageId) {
        try {
            var db = getDatabase();
            db.transaction(function(tx) {
                tx.executeSql('DELETE FROM messages WHERE id = ?', [messageId]);
            });
            DebugLogger.logInfo("SimpleDatabase", "Deleted message: " + messageId);
            return true;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to delete message: " + e.toString());
            return false;
        }
    }
    
    function updateConversationName(conversationId, newName) {
        try {
            var db = getDatabase();
            
            db.transaction(function(tx) {
                tx.executeSql('UPDATE conversations SET name = ? WHERE id = ?', [newName, conversationId]);
            });
            
            DebugLogger.logInfo("SimpleDatabase", "Updated conversation " + conversationId + " name to: " + newName);
            return true;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to update conversation name: " + e.toString());
            return false;
        }
    }
    
    function loadMessages(conversationId) {
        try {
            var db = getDatabase();
            var messages = [];
            
            db.readTransaction(function(tx) {
                var rs = tx.executeSql('SELECT * FROM messages WHERE conversation_id = ? ORDER BY timestamp', [conversationId]);
                for (var i = 0; i < rs.rows.length; i++) {
                    var row = rs.rows.item(i);
                    var item = {
                        id: row.id,
                        conversation_id: row.conversation_id,
                        role: row.role,
                        message: row.message,
                        timestamp: row.timestamp || Date.now(),
                        provider_alias: row.provider_alias,
                        model_name: row.model_name,
                        images_json: row.image_paths || "[]",
                        display: row.display || "",
                        thinking: row.thinking || ""
                    };
                    messages.push(item);
                }
            });
            
            DebugLogger.logInfo("SimpleDatabase", "Loaded " + messages.length + " messages for conversation " + conversationId);
            return messages;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to load messages: " + e.toString());
            return [];
        }
    }
    
    // thinking: the model's thinking of a bot message, stored up to ThinkingText.MAX_STORED characters
    function saveMessage(conversationId, role, message, providerAlias, modelName, imagePaths, display, thinking) {
        try {
            var db = getDatabase();
            var timestamp = Date.now();
            var provider = providerAlias || null;
            var model = modelName || null;
            var pathsJson = (imagePaths && imagePaths.length > 0)
                ? JSON.stringify(imagePaths.map(function(p) { return p.toString(); }))
                : null;
            var insertedId = -1;

            db.transaction(function(tx) {
                var rs = tx.executeSql('INSERT INTO messages (conversation_id, role, message, timestamp, provider_alias, model_name, image_paths, display, thinking) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
                            [conversationId, role, message, timestamp, provider, model, pathsJson, display || null, ThinkingText.cap(thinking) || null]);
                insertedId = rs.insertId;
            });

            var logDetails = role;
            if (provider && model) {
                logDetails += " (" + provider + " / " + model + ")";
            }
            DebugLogger.logVerbose("SimpleDatabase", "Saved message for conversation " + conversationId + ": " + logDetails);
            return insertedId;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to save message: " + e.toString());
            return -1;
        }
    }
    
    // --- Assistant days and chat history for the assistant's tools -------------------
    // Synchronous like the rest of this file. Claude Generated.

    // The conversation of one day (created on first use). Returns its id, 0 on failure.
    function findOrCreateAssistantDay(day, name) {
        try {
            var db = getDatabase();
            var id = 0;
            db.transaction(function(tx) {
                var rs = tx.executeSql("SELECT id FROM conversations WHERE kind = 'assistant' AND day = ? ORDER BY id LIMIT 1", [day]);
                if (rs.rows.length > 0) {
                    id = rs.rows.item(0).id;
                } else {
                    var ins = tx.executeSql("INSERT INTO conversations (name, kind, day) VALUES (?, 'assistant', ?)", [name, day]);
                    id = ins.insertId;
                }
            });
            return id;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to open assistant day: " + e.toString());
            return 0;
        }
    }

    // Assistant days, newest first: [{ id, name, day, message_count, last_activity }]
    function loadAssistantDays() {
        var out = [];
        try {
            var db = getDatabase();
            db.readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT c.id, c.name, c.day, COUNT(m.id) AS message_count, MAX(m.timestamp) AS last_activity " +
                                       "FROM conversations c LEFT JOIN messages m ON m.conversation_id = c.id " +
                                       "WHERE c.kind = 'assistant' GROUP BY c.id ORDER BY c.day DESC, c.id DESC");
                for (var i = 0; i < rs.rows.length; i++) out.push(rs.rows.item(i));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to load assistant days: " + e.toString());
        }
        return out;
    }

    // For the chat_* tools: conversations newest first, with a kind label
    // [{ id, name, kind, day, message_count, last_activity }]
    function chatsForTool(limit, includeTasks) {
        var out = [];
        try {
            var db = getDatabase();
            db.readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT c.id, c.name, COALESCE(c.kind, 'chat') AS kind, c.day, " +
                                       "COUNT(m.id) AS message_count, MAX(m.timestamp) AS last_activity " +
                                       "FROM conversations c LEFT JOIN messages m ON m.conversation_id = c.id " +
                                       (includeTasks ? "" : "WHERE COALESCE(c.kind, 'chat') <> 'task' ") +
                                       "GROUP BY c.id HAVING message_count > 0 ORDER BY last_activity DESC LIMIT ?", [limit]);
                for (var i = 0; i < rs.rows.length; i++) out.push(rs.rows.item(i));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "chatsForTool failed: " + e.toString());
        }
        return out;
    }

    // Messages containing `text` (case-insensitive) with their conversation:
    // [{ conversation_id, name, kind, role, timestamp, message }]
    function searchMessagesForTool(text, limit) {
        var out = [];
        try {
            var db = getDatabase();
            db.readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT m.conversation_id, c.name, COALESCE(c.kind, 'chat') AS kind, m.role, m.timestamp, m.message " +
                                       "FROM messages m JOIN conversations c ON c.id = m.conversation_id " +
                                       "WHERE m.message LIKE ? AND m.role IN ('user', 'bot') ORDER BY m.timestamp DESC LIMIT ?",
                                       ["%" + text.replace(/[%_]/g, "") + "%", limit]);
                for (var i = 0; i < rs.rows.length; i++) out.push(rs.rows.item(i));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "searchMessagesForTool failed: " + e.toString());
        }
        return out;
    }

    // Messages of one conversation, oldest first, for chat_read. [{ role, timestamp, message }]
    // Without the thinking, so without answers that are nothing else
    function messagesForTool(conversationId) {
        var out = [];
        try {
            var db = getDatabase();
            db.readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT role, timestamp, message FROM messages WHERE conversation_id = ? AND (role = 'user' OR (role = 'bot' AND message <> '')) ORDER BY id", [conversationId]);
                for (var i = 0; i < rs.rows.length; i++) out.push(rs.rows.item(i));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "messagesForTool failed: " + e.toString());
        }
        return out;
    }

    // --- Compaction and the previous day's summary (assistant conversations) ---------
    // Synchronous, exceptions logged. Claude Generated.

    // { kind, day, summary, summary_upto, carry_over, carry_day } of one conversation, or null.
    function compactionState(conversationId) {
        var out = null;
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT COALESCE(kind, 'chat') AS kind, day, summary, summary_upto, carry_over, carry_day " +
                                       "FROM conversations WHERE id = ?", [conversationId]);
                if (rs.rows.length > 0) {
                    var r = rs.rows.item(0);
                    out = { kind: r.kind, day: r.day || "", summary: r.summary || "", summary_upto: r.summary_upto || 0,
                            carry_over: r.carry_over || "", carry_day: r.carry_day || "" };
                }
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "compactionState failed: " + e.toString());
        }
        return out;
    }

    function saveCompactionSummary(conversationId, summary, uptoId) {
        try {
            getDatabase().transaction(function(tx) {
                tx.executeSql("UPDATE conversations SET summary = ?, summary_upto = ? WHERE id = ?", [summary, uptoId, conversationId]);
            });
            DebugLogger.logInfo("SimpleDatabase", "Saved summary of conversation " + conversationId + " up to message " + uptoId
                                + " (" + summary.length + " characters)");
            return true;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "saveCompactionSummary failed: " + e.toString());
            return false;
        }
    }

    function saveCarryOver(conversationId, text, day) {
        try {
            getDatabase().transaction(function(tx) {
                tx.executeSql("UPDATE conversations SET carry_over = ?, carry_day = ? WHERE id = ?", [text, day, conversationId]);
            });
            DebugLogger.logInfo("SimpleDatabase", "Saved summary of " + day + " into conversation " + conversationId
                                + " (" + text.length + " characters)");
            return true;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "saveCarryOver failed: " + e.toString());
            return false;
        }
    }

    // Claude Generated: the stored "Folder access" of a chat (JSON text, "" = off)
    function folderAccess(conversationId) {
        var out = "";
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT folder_access FROM conversations WHERE id = ?", [conversationId]);
                if (rs.rows.length > 0) out = rs.rows.item(0).folder_access || "";
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "folderAccess failed: " + e.toString());
        }
        return out;
    }

    // Claude Generated: store the "Folder access" of a chat ("" or null = off)
    function saveFolderAccess(conversationId, text) {
        try {
            getDatabase().transaction(function(tx) {
                tx.executeSql("UPDATE conversations SET folder_access = ? WHERE id = ?", [text ? text : null, conversationId]);
            });
            DebugLogger.logInfo("SimpleDatabase", "Folder access of conversation " + conversationId + ": " + (text ? text : "off"));
            return true;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "saveFolderAccess failed: " + e.toString());
            return false;
        }
    }

    // The most recent assistant day before `day` that has user/bot messages:
    // { id, day, summary, summary_upto } or null.
    function previousAssistantDay(day) {
        var out = null;
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT c.id, c.day, c.summary, c.summary_upto FROM conversations c " +
                                       "WHERE c.kind = 'assistant' AND c.day < ? AND EXISTS (SELECT 1 FROM messages m " +
                                       "WHERE m.conversation_id = c.id AND m.role IN ('user', 'bot')) " +
                                       "ORDER BY c.day DESC, c.id DESC LIMIT 1", [day]);
                if (rs.rows.length > 0) {
                    var r = rs.rows.item(0);
                    out = { id: r.id, day: r.day, summary: r.summary || "", summary_upto: r.summary_upto || 0 };
                }
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "previousAssistantDay failed: " + e.toString());
        }
        return out;
    }

    // --- Tasks ----------------------------------------------------------------
    // All methods follow the file's contract: synchronous, exceptions swallowed,
    // returning a sentinel (id | 0, bool, []). - Claude Generated

    // background (optional, Claude Generated): "Start in the background", true/false; undefined
    // stores NULL (counts as on for a scheduled assistant task)
    function createTask(name, prompt, aliasId, model, webSearch, autoWebFetch, assistant, schedule, dest, background) {
        try {
            var db = getDatabase();
            var taskId = 0;
            db.transaction(function(tx) {
                var rs = tx.executeSql(
                    'INSERT INTO tasks (name, prompt, provider_alias, model_name, web_search, auto_web_fetch, created_at, last_run_at, run_count, assistant, schedule, dest, background) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [name, prompt, aliasId || null, model || null,
                     (webSearch === undefined ? -1 : webSearch),
                     (autoWebFetch === undefined ? -1 : autoWebFetch),
                     Date.now(), null, 0, assistant ? 1 : 0, schedule || null, dest === 'own' ? 'own' : 'day',
                     background === undefined || background === null ? null : (background ? 1 : 0)]);
                taskId = rs.insertId;
                skipTodayIfPassed(tx, taskId, schedule);
            });
            DebugLogger.logInfo("SimpleDatabase", "Created task with ID: " + taskId);
            return taskId;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to create task: " + e.toString());
            return 0;
        }
    }

    // background (optional, Claude Generated): true/false sets "Start in the background";
    // undefined leaves it as it is (callers that do not edit it, e.g. ChatPage saving a prompt)
    function updateTask(taskId, name, prompt, aliasId, model, webSearch, autoWebFetch, assistant, schedule, dest, background) {
        try {
            var db = getDatabase();
            db.transaction(function(tx) {
                var before = tx.executeSql('SELECT schedule FROM tasks WHERE id = ?', [taskId]);
                var oldSchedule = before.rows.length > 0 ? (before.rows.item(0).schedule || "") : "";
                tx.executeSql(
                    'UPDATE tasks SET name = ?, prompt = ?, provider_alias = ?, model_name = ?, web_search = ?, auto_web_fetch = ?, assistant = ?, schedule = ?, dest = ? WHERE id = ?',
                    [name, prompt, aliasId || null, model || null,
                     (webSearch === undefined ? -1 : webSearch),
                     (autoWebFetch === undefined ? -1 : autoWebFetch),
                     assistant ? 1 : 0, schedule || null, dest === 'own' ? 'own' : 'day', taskId]);
                if (background !== undefined && background !== null)
                    tx.executeSql('UPDATE tasks SET background = ? WHERE id = ?', [background ? 1 : 0, taskId]);
                if ((schedule || "") !== oldSchedule) skipTodayIfPassed(tx, taskId, schedule);
            });
            DebugLogger.logInfo("SimpleDatabase", "Updated task: " + taskId);
            return true;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to update task: " + e.toString());
            return false;
        }
    }

    function loadTasks() {
        try {
            var db = getDatabase();
            var tasks = [];
            db.readTransaction(function(tx) {
                var rs = tx.executeSql('SELECT * FROM tasks ORDER BY COALESCE(last_run_at, created_at) DESC');
                for (var i = 0; i < rs.rows.length; i++) {
                    tasks.push(rs.rows.item(i));
                }
            });
            DebugLogger.logInfo("SimpleDatabase", "Loaded " + tasks.length + " tasks");
            return tasks;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to load tasks: " + e.toString());
            return loadTasksSimple();
        }
    }

    // Mirrors the loadConversations/loadConversationsSimple pair: a task list survives a
    // schema hiccup the same way the chat list does. - Claude Generated
    function loadTasksSimple() {
        try {
            var db = getDatabase();
            var tasks = [];
            db.readTransaction(function(tx) {
                var rs = tx.executeSql('SELECT * FROM tasks ORDER BY id DESC');
                for (var i = 0; i < rs.rows.length; i++) {
                    tasks.push(rs.rows.item(i));
                }
            });
            return tasks;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to load tasks (simple): " + e.toString());
            return [];
        }
    }

    // Deleting a task keeps its runs: they are real conversation history the user may have
    // spent weeks accumulating, and LocalStorage has no undo. The runs simply lose their
    // tag and reappear in the normal chat list. - Claude Generated
    function deleteTask(taskId) {
        try {
            var db = getDatabase();
            db.transaction(function(tx) {
                tx.executeSql('UPDATE conversations SET kind = NULL, task_id = NULL WHERE task_id = ?', [taskId]);
                tx.executeSql('DELETE FROM tasks WHERE id = ?', [taskId]);
            });
            DebugLogger.logInfo("SimpleDatabase", "Deleted task (runs orphaned to chats): " + taskId);
            return true;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to delete task: " + e.toString());
            return false;
        }
    }

    // Sibling of createConversation() rather than an extra parameter on it, so the existing
    // signature and its callers stay untouched. - Claude Generated
    // A schedule set after its time has passed today starts tomorrow, not at once (the Run
    // command starts a task immediately). Claude Generated
    function skipTodayIfPassed(tx, taskId, schedule) {
        if (!schedule) return;
        var now = new Date();
        var hhmm = ("0" + now.getHours()).slice(-2) + ":" + ("0" + now.getMinutes()).slice(-2);
        if (schedule <= hhmm) {
            var day = now.getFullYear() + "-" + ("0" + (now.getMonth() + 1)).slice(-2) + "-" + ("0" + now.getDate()).slice(-2);
            tx.executeSql("UPDATE tasks SET last_auto_day = ? WHERE id = ?", [day, taskId]);
        }
    }

    // Assistant tasks with a daily time that is due now and did not run automatically today.
    // hhmm = "HH:MM" of now; the schedule compares as a zero-padded string. Claude Generated
    function dueAssistantTasks(day, hhmm) {
        var out = [];
        try {
            var db = getDatabase();
            db.readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT * FROM tasks WHERE assistant = 1 AND schedule IS NOT NULL AND schedule <> '' " +
                                       "AND schedule <= ? AND COALESCE(last_auto_day, '') <> ?", [hhmm, day]);
                for (var i = 0; i < rs.rows.length; i++) out.push(rs.rows.item(i));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "dueAssistantTasks failed: " + e.toString());
        }
        return out;
    }

    function markTaskAutoRun(taskId, day) {
        try {
            getDatabase().transaction(function(tx) {
                tx.executeSql("UPDATE tasks SET last_auto_day = ? WHERE id = ?", [day, taskId]);
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "markTaskAutoRun failed: " + e.toString());
        }
    }

    function createTaskConversation(name, taskId) {
        try {
            var db = getDatabase();
            var conversationId = 0;
            db.transaction(function(tx) {
                var rs = tx.executeSql("INSERT INTO conversations (name, kind, task_id) VALUES (?, 'task', ?)", [name, taskId]);
                conversationId = rs.insertId;
            });
            DebugLogger.logInfo("SimpleDatabase", "Created task-run conversation " + conversationId + " for task " + taskId);
            return conversationId;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to create task-run conversation: " + e.toString());
            return 0;
        }
    }

    // Reuses the enhanced query verbatim with WHERE c.task_id = ?, so run rows carry
    // message_count / last_activity / last_provider / last_model and the chat delegate can
    // render them unchanged. - Claude Generated
    function loadTaskRuns(taskId) {
        try {
            var db = getDatabase();
            var runs = [];
            db.readTransaction(function(tx) {
                var query = "SELECT c.*, " +
                    "COUNT(m.id) as message_count, " +
                    "MIN(m.timestamp) as first_activity, " +
                    "MAX(m.timestamp) as last_activity, " +
                    "(SELECT m2.provider_alias FROM messages m2 " +
                    "WHERE m2.conversation_id = c.id AND m2.role = 'bot' " +
                    "ORDER BY m2.timestamp DESC LIMIT 1) as last_provider, " +
                    "(SELECT m2.model_name FROM messages m2 " +
                    "WHERE m2.conversation_id = c.id AND m2.role = 'bot' " +
                    "ORDER BY m2.timestamp DESC LIMIT 1) as last_model " +
                    "FROM conversations c " +
                    "LEFT JOIN messages m ON c.id = m.conversation_id " +
                    "WHERE c.task_id = ? " +
                    "GROUP BY c.id " +
                    "ORDER BY COALESCE(last_activity, c.id) DESC";
                var rs = tx.executeSql(query, [taskId]);
                for (var i = 0; i < rs.rows.length; i++) {
                    var row = rs.rows.item(i);
                    row.message_count = row.message_count || 0;
                    row.first_activity = row.first_activity || Date.now();
                    row.last_activity = row.last_activity || Date.now();
                    row.last_provider = row.last_provider || null;
                    row.last_model = row.last_model || null;
                    runs.push(row);
                }
            });
            DebugLogger.logInfo("SimpleDatabase", "Loaded " + runs.length + " runs for task " + taskId);
            return runs;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to load task runs: " + e.toString());
            return [];
        }
    }

    // Bumps the denormalised counters when a run is started. - Claude Generated
    function touchTaskRun(taskId) {
        try {
            var db = getDatabase();
            db.transaction(function(tx) {
                tx.executeSql('UPDATE tasks SET last_run_at = ?, run_count = COALESCE(run_count, 0) + 1 WHERE id = ?', [Date.now(), taskId]);
            });
            return true;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to touch task run: " + e.toString());
            return false;
        }
    }

    // --- To-dos ------------------------------------------------------------------
    // Synchronous like the rest of this file, exceptions logged, sentinels returned (id | 0,
    // bool, [] or null). Only ids and sizes are logged, never titles or notes. Who may do which
    // transition is decided by the callers (TodoTab: the user; TodoTools.js via ChatPage: the
    // assistant), the WHERE clauses only keep each transition to its valid start state.
    // The SQL texts live in one map so they can be checked outside QML (one line each).
    // Claude Generated

    readonly property int todoTitleMax: 200
    readonly property int todoNotesMax: 2000
    readonly property int todoSourceMax: 200

    readonly property var todoSql: ({
        insert: "INSERT INTO todos (title, notes, due, due_time, status, origin, done_by, done_proposed, created_at, updated_at, done_at, source, reminded_at) VALUES (?, ?, ?, ?, ?, ?, NULL, 0, ?, ?, NULL, ?, NULL)",
        update: "UPDATE todos SET title = ?, notes = ?, due = ?, due_time = ?, reminded_at = CASE WHEN COALESCE(due, '') = COALESCE(?, '') AND COALESCE(due_time, '') = COALESCE(?, '') THEN reminded_at ELSE NULL END, updated_at = ? WHERE id = ?",
        get: "SELECT * FROM todos WHERE id = ?",
        setDone: "UPDATE todos SET status = 'done', done_by = ?, done_at = ?, done_proposed = 0, updated_at = ? WHERE id = ? AND status IN ('open', 'done')",
        setOpen: "UPDATE todos SET status = 'open', done_by = NULL, done_at = NULL, done_proposed = 0, reminded_at = NULL, updated_at = ? WHERE id = ? AND status IN ('open', 'done')",
        reopen: "UPDATE todos SET status = 'open', done_by = NULL, done_at = NULL, done_proposed = 0, reminded_at = NULL, updated_at = ? WHERE id = ? AND status = 'done'",
        acceptProposed: "UPDATE todos SET status = 'open', updated_at = ? WHERE id = ? AND status = 'proposed'",
        dismissProposed: "DELETE FROM todos WHERE id = ? AND status = 'proposed'",
        setDoneProposed: "UPDATE todos SET done_proposed = ?, updated_at = ? WHERE id = ? AND status = 'open'",
        acceptDoneProposal: "UPDATE todos SET status = 'done', done_by = 'assistant', done_at = ?, done_proposed = 0, updated_at = ? WHERE id = ? AND status = 'open' AND done_proposed = 1",
        remove: "DELETE FROM todos WHERE id = ?",
        setOrigin: "UPDATE todos SET conversation_id = ? WHERE id = ?",
        setDoneOrigin: "UPDATE todos SET done_conversation_id = ? WHERE id = ? AND status = 'open' AND done_proposed = 1",
        listDoneAcceptedSince: "SELECT * FROM todos WHERE status = 'done' AND done_by = 'assistant' AND done_at >= ? ORDER BY done_at DESC, id DESC LIMIT ?",
        markReminded: "UPDATE todos SET reminded_at = ? WHERE id = ? AND status = 'open' AND reminded_at IS NULL",
        listReminders: "SELECT * FROM todos WHERE status = 'open' AND due IS NOT NULL AND due <> '' AND due_time IS NOT NULL AND due_time <> '' AND reminded_at IS NULL ORDER BY due, due_time, id",
        listOpen: "SELECT * FROM todos WHERE status = 'open' ORDER BY CASE WHEN due IS NULL OR due = '' THEN 1 ELSE 0 END, due, CASE WHEN due_time IS NULL OR due_time = '' THEN 1 ELSE 0 END, due_time, created_at, id LIMIT ?",
        listProposed: "SELECT * FROM todos WHERE status = 'proposed' ORDER BY created_at, id LIMIT ?",
        listSuggestedDone: "SELECT * FROM todos WHERE status = 'open' AND done_proposed = 1 ORDER BY CASE WHEN due IS NULL OR due = '' THEN 1 ELSE 0 END, due, CASE WHEN due_time IS NULL OR due_time = '' THEN 1 ELSE 0 END, due_time, created_at, id LIMIT ?",
        listDone: "SELECT * FROM todos WHERE status = 'done' ORDER BY done_at DESC, id DESC LIMIT ?",
        counts: "SELECT SUM(CASE WHEN status = 'open' THEN 1 ELSE 0 END) AS open_count, SUM(CASE WHEN status = 'proposed' OR (status = 'open' AND done_proposed = 1) THEN 1 ELSE 0 END) AS suggested_count, SUM(CASE WHEN status = 'open' AND due IS NOT NULL AND due <> '' AND due < ? THEN 1 ELSE 0 END) AS overdue_count, SUM(CASE WHEN status = 'open' AND due = ? THEN 1 ELSE 0 END) AS today_count, SUM(CASE WHEN status = 'done' THEN 1 ELSE 0 END) AS done_count FROM todos"
    })

    // Title: whitespace collapsed, trimmed, cut at todoTitleMax. Claude Generated
    function todoCleanTitle(title) {
        return String(title || "").replace(/\s+/g, " ").replace(/^\s+|\s+$/g, "").substring(0, todoTitleMax);
    }

    // 'YYYY-MM-DD' of a real calendar day, otherwise null. Claude Generated
    function todoCleanDue(due) {
        var s = String(due || "").replace(/^\s+|\s+$/g, "");
        var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
        if (!m) return null;
        var d = new Date(parseInt(m[1], 10), parseInt(m[2], 10) - 1, parseInt(m[3], 10));
        if (d.getFullYear() !== parseInt(m[1], 10) || d.getMonth() !== parseInt(m[2], 10) - 1
                || d.getDate() !== parseInt(m[3], 10)) return null;
        return s;
    }

    // 'HH:MM' (24 h) when the due date is valid and the time is, otherwise null: a time without
    // a date is dropped. Claude Generated
    function todoCleanDueTime(due, dueTime) {
        if (!todoCleanDue(due)) return null;
        return TodoReminders.validTime(dueTime);
    }

    // A row as a plain object without NULLs (ListModel cannot hold null). Claude Generated
    function _todoRow(r) {
        return { id: r.id, title: r.title || "", notes: r.notes || "", due: r.due || "",
                 due_time: r.due_time || "", reminded_at: r.reminded_at || 0,
                 status: r.status || "open", origin: r.origin || "user", done_by: r.done_by || "",
                 done_proposed: r.done_proposed === 1 ? 1 : 0, created_at: r.created_at || 0,
                 updated_at: r.updated_at || 0, done_at: r.done_at || 0, source: r.source || "",
                 conversation_id: r.conversation_id || 0, done_conversation_id: r.done_conversation_id || 0 };
    }

    // status: 'open' (by hand, or the assistant in an attended chat) | 'proposed' (the assistant
    // in an unattended run). dueTime: optional 'HH:MM', kept only with a valid due date.
    // conversationId: optional, the chat whose tool call made the item (origin on the action
    // dashboard). Returns the new id, 0 on failure or an empty title. Claude Generated
    function createTodo(title, notes, due, origin, status, source, dueTime, conversationId) {
        var t = todoCleanTitle(title);
        if (!t) return 0;
        try {
            var id = 0;
            var now = Date.now();
            getDatabase().transaction(function(tx) {
                var rs = tx.executeSql(todoSql.insert,
                    [t, String(notes || "").substring(0, todoNotesMax) || null, todoCleanDue(due), todoCleanDueTime(due, dueTime),
                     status === "proposed" ? "proposed" : "open", origin === "assistant" ? "assistant" : "user",
                     now, now, String(source || "").replace(/^\s+|\s+$/g, "").substring(0, todoSourceMax) || null]);
                id = parseInt(rs.insertId, 10) || 0;
                var cid = parseInt(conversationId, 10) || 0;
                if (id > 0 && cid > 0) tx.executeSql(todoSql.setOrigin, [cid, id]);
            });
            DebugLogger.logInfo("SimpleDatabase", "Created to-do " + id + " (" + (status === "proposed" ? "proposed" : "open")
                                + ", " + (origin === "assistant" ? "assistant" : "user") + ", " + t.length + " characters"
                                + (todoCleanDueTime(due, dueTime) ? ", with due time" : "") + ")");
            if (id > 0) todoDataChanged();
            return id;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "createTodo failed: " + e.toString());
            return 0;
        }
    }

    // Runs one UPDATE/DELETE of todoSql; true when a row changed. Claude Generated
    function _todoWrite(what, sql, args, id) {
        try {
            var changed = 0;
            getDatabase().transaction(function(tx) {
                changed = tx.executeSql(sql, args).rowsAffected;
            });
            DebugLogger.logInfo("SimpleDatabase", "To-do " + id + ": " + what + (changed > 0 ? "" : " (no change)"));
            if (changed > 0) todoDataChanged();
            return changed > 0;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "To-do " + id + ": " + what + " failed: " + e.toString());
            return false;
        }
    }

    // The user's edit (title, notes, due date and time; status and source stay). reminded_at is
    // reset only when the due date or time changes (SQL). Claude Generated
    function updateTodo(id, title, notes, due, dueTime) {
        var t = todoCleanTitle(title);
        if (!t) return false;
        var d = todoCleanDue(due);
        var tm = todoCleanDueTime(due, dueTime);
        return _todoWrite("update", todoSql.update,
                          [t, String(notes || "").substring(0, todoNotesMax) || null, d, tm, d, tm, Date.now(), id], id);
    }

    // The user ticks off (done = true) or unticks an item. Claude Generated
    function setTodoDone(id, done) {
        var now = Date.now();
        return done ? _todoWrite("done (user)", todoSql.setDone, ["user", now, now, id], id)
                    : _todoWrite("open again (user)", todoSql.setOpen, [now, id], id);
    }

    // The assistant's todo_reopen: only a done item becomes open again. Claude Generated
    function reopenTodo(id) {
        return _todoWrite("reopened", todoSql.reopen, [Date.now(), id], id);
    }

    // A suggested item (unattended run): Accept makes it open, Dismiss deletes it. Claude Generated
    function acceptProposedTodo(id) {
        return _todoWrite("suggestion accepted", todoSql.acceptProposed, [Date.now(), id], id);
    }

    function dismissProposedTodo(id) {
        return _todoWrite("suggestion dismissed", todoSql.dismissProposed, [id], id);
    }

    // The assistant's todo_done sets the flag (never the status); the user's Reject clears it.
    // Claude Generated
    // conversationId: optional, the chat whose todo_done suggested it (origin on the action
    // dashboard; unknown = NULL, so an older suggestion's chat is not kept for a new one).
    function setTodoDoneProposed(id, flag, conversationId) {
        var ok = _todoWrite(flag ? "done suggested" : "done suggestion cleared", todoSql.setDoneProposed,
                            [flag ? 1 : 0, Date.now(), id], id);
        if (ok && flag) {
            var cid = parseInt(conversationId, 10) || 0;
            try {
                getDatabase().transaction(function(tx) { tx.executeSql(todoSql.setDoneOrigin, [cid > 0 ? cid : null, id]); });
            } catch (e) {
                DebugLogger.logError("SimpleDatabase", "To-do " + id + ": origin of the done suggestion not stored: " + e.toString());
            }
        }
        return ok;
    }

    // The user accepts the assistant's "done": done_by = 'assistant'. Claude Generated
    function acceptTodoDoneProposal(id) {
        var now = Date.now();
        return _todoWrite("done suggestion accepted", todoSql.acceptDoneProposal, [now, now, id], id);
    }

    function rejectTodoDoneProposal(id) {
        return setTodoDoneProposed(id, false);
    }

    function deleteTodo(id) {
        return _todoWrite("deleted", todoSql.remove, [id], id);
    }

    // Records that the reminder at the due time was sent (only once per due date+time). Claude Generated
    function markTodoReminded(id, when) {
        return _todoWrite("reminder sent", todoSql.markReminded, [when || Date.now(), id], id);
    }

    // Open items with a due date and time whose reminder was not sent yet (TodoReminders.js
    // picks the due ones). Claude Generated
    function loadTodoReminderCandidates() {
        var out = [];
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql(todoSql.listReminders);
                for (var i = 0; i < rs.rows.length; i++) out.push(_todoRow(rs.rows.item(i)));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "loadTodoReminderCandidates failed: " + e.toString());
        }
        return out;
    }

    // One item or null. Claude Generated
    function getTodo(id) {
        var out = null;
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql(todoSql.get, [id]);
                if (rs.rows.length > 0) out = _todoRow(rs.rows.item(0));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "getTodo failed: " + e.toString());
        }
        return out;
    }

    // which: 'open' (due date first, within a day items with a time by time, then the ones
    // without; items without a date last, then age) | 'proposed' |
    // 'suggestedDone' (open with done_proposed) | 'done' (most recent first). Claude Generated
    function loadTodos(which, limit) {
        var sql = which === "proposed" ? todoSql.listProposed
                : which === "suggestedDone" ? todoSql.listSuggestedDone
                : which === "done" ? todoSql.listDone : todoSql.listOpen;
        var out = [];
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql(sql, [limit > 0 ? limit : -1]);
                for (var i = 0; i < rs.rows.length; i++) out.push(_todoRow(rs.rows.item(i)));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "loadTodos(" + which + ") failed: " + e.toString());
        }
        return out;
    }

    // "Done today" of the action dashboard: "done" suggestions the user accepted since sinceMs
    // (status 'done', done_by 'assistant'), newest first. Claude Generated
    function loadTodosDoneAcceptedSince(sinceMs, limit) {
        var out = [];
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql(todoSql.listDoneAcceptedSince, [sinceMs || 0, limit > 0 ? limit : -1]);
                for (var i = 0; i < rs.rows.length; i++) out.push(_todoRow(rs.rows.item(i)));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "loadTodosDoneAcceptedSince failed: " + e.toString());
        }
        return out;
    }

    // { open, suggested, overdue, today, done } for today = 'YYYY-MM-DD'. Claude Generated
    function todoCounts(today) {
        var out = { open: 0, suggested: 0, overdue: 0, today: 0, done: 0 };
        try {
            getDatabase().readTransaction(function(tx) {
                var r = tx.executeSql(todoSql.counts, [today, today]).rows.item(0);
                out = { open: r.open_count || 0, suggested: r.suggested_count || 0,
                        overdue: r.overdue_count || 0, today: r.today_count || 0, done: r.done_count || 0 };
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "todoCounts failed: " + e.toString());
        }
        return out;
    }

    // --- Proposals (cards in the chat; js/Proposals.js has the rules) ----------------------
    // Claude Generated

    // A row as a plain object; payload parsed ({} when broken)
    function _proposalRow(r) {
        var pl = {};
        try { pl = JSON.parse(r.payload || "{}") || {}; } catch (e) { pl = {}; }
        return { id: r.id, kind: r.kind || "", payload: pl, status: r.status || "pending",
                 conversation_id: r.conversation_id || 0, message_id: r.message_id || 0,
                 created_at: r.created_at || 0, decided_at: r.decided_at || 0, result: r.result || "" };
    }

    // New pending proposal; returns its id, 0 on failure
    function createProposal(kind, payload, conversationId, messageId) {
        conversationId = parseInt(conversationId, 10) || 0;
        messageId = parseInt(messageId, 10) || 0;
        try {
            var id = 0;
            getDatabase().transaction(function(tx) {
                var rs = tx.executeSql("INSERT INTO proposals (kind, payload, status, conversation_id, message_id, created_at) VALUES (?, ?, 'pending', ?, ?, ?)",
                                       [String(kind || ""), JSON.stringify(payload || {}), conversationId > 0 ? conversationId : 0,
                                        messageId > 0 ? messageId : 0, Date.now()]);
                id = parseInt(rs.insertId, 10) || 0;
            });
            DebugLogger.logInfo("SimpleDatabase", "Created proposal " + id + " (" + kind + ", conversation " + conversationId + ")");
            if (id > 0) proposalDataChanged();
            return id;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "createProposal failed: " + e.toString());
            return 0;
        }
    }

    function getProposal(id) {
        var out = null;
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT * FROM proposals WHERE id = ?", [id]);
                if (rs.rows.length > 0) out = _proposalRow(rs.rows.item(0));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "getProposal failed: " + e.toString());
        }
        return out;
    }

    // which: 'open' (pending + failed, oldest first) | 'all' (newest first)
    function loadProposals(which) {
        var out = [];
        var sql = which === "open"
                ? "SELECT * FROM proposals WHERE status IN ('pending', 'failed') ORDER BY created_at, id"
                : "SELECT * FROM proposals ORDER BY created_at DESC, id DESC";
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql(sql);
                for (var i = 0; i < rs.rows.length; i++) out.push(_proposalRow(rs.rows.item(i)));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "loadProposals failed: " + e.toString());
        }
        return out;
    }

    // "Done today" of the action dashboard: proposals the user accepted or dismissed since
    // sinceMs (decided_at), newest first. 'failed' is still open and not listed. Claude Generated
    function loadDecidedProposals(sinceMs, limit) {
        var out = [];
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT * FROM proposals WHERE status IN ('accepted', 'dismissed') AND decided_at >= ? ORDER BY decided_at DESC, id DESC LIMIT ?",
                                       [sinceMs || 0, limit > 0 ? limit : -1]);
                for (var i = 0; i < rs.rows.length; i++) out.push(_proposalRow(rs.rows.item(i)));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "loadDecidedProposals failed: " + e.toString());
        }
        return out;
    }

    // All proposals of one chat (any status), oldest first: the cards under its messages
    function loadConversationProposals(conversationId) {
        var out = [];
        if (!(conversationId > 0)) return out;
        try {
            getDatabase().readTransaction(function(tx) {
                var rs = tx.executeSql("SELECT * FROM proposals WHERE conversation_id = ? ORDER BY created_at, id", [conversationId]);
                for (var i = 0; i < rs.rows.length; i++) out.push(_proposalRow(rs.rows.item(i)));
            });
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "loadConversationProposals failed: " + e.toString());
        }
        return out;
    }

    // The bot message is saved: its proposals (made while it was written) get its id and the chat
    // id (a chat created lazily with that message). Only rows not linked yet. Returns rows changed.
    function linkProposals(ids, conversationId, messageId) {
        // insertId arrives as a string in LocalStorage
        messageId = parseInt(messageId, 10) || 0;
        conversationId = parseInt(conversationId, 10) || 0;
        if (!ids || !ids.length || !(messageId > 0)) return 0;
        var changed = 0;
        try {
            getDatabase().transaction(function(tx) {
                for (var i = 0; i < ids.length; i++)
                    changed += tx.executeSql("UPDATE proposals SET message_id = ?, conversation_id = ? WHERE id = ? AND COALESCE(message_id, 0) = 0",
                                             [messageId, conversationId, ids[i]]).rowsAffected;
            });
            DebugLogger.logInfo("SimpleDatabase", "Linked " + changed + " proposal(s) to message " + messageId);
            if (changed > 0) proposalDataChanged();
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "linkProposals failed: " + e.toString());
        }
        return changed;
    }

    // Conditional status change: only while the row's status is one of fromStatuses (the atomic
    // claim of js/Proposals.js). true when the row changed.
    function setProposalStatus(id, status, result, fromStatuses) {
        var from = (fromStatuses && fromStatuses.length) ? fromStatuses : ["pending"];
        var marks = from.map(function() { return "?"; }).join(", ");
        try {
            var changed = 0;
            getDatabase().transaction(function(tx) {
                changed = tx.executeSql("UPDATE proposals SET status = ?, result = ?, decided_at = ? WHERE id = ? AND status IN (" + marks + ")",
                                        [status, String(result || ""), Date.now(), id].concat(from)).rowsAffected;
            });
            DebugLogger.logInfo("SimpleDatabase", "Proposal " + id + " -> " + status + (changed > 0 ? "" : " (no change)"));
            if (changed > 0) proposalDataChanged();
            return changed > 0;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "setProposalStatus failed: " + e.toString());
            return false;
        }
    }

    // The user changed an open proposal: new payload, pending again, result cleared
    function updateProposalPayload(id, payload) {
        try {
            var changed = 0;
            getDatabase().transaction(function(tx) {
                changed = tx.executeSql("UPDATE proposals SET payload = ?, status = 'pending', result = '', decided_at = NULL WHERE id = ? AND status IN ('pending', 'failed')",
                                        [JSON.stringify(payload || {}), id]).rowsAffected;
            });
            DebugLogger.logInfo("SimpleDatabase", "Proposal " + id + " changed" + (changed > 0 ? "" : " (no change)"));
            if (changed > 0) proposalDataChanged();
            return changed > 0;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "updateProposalPayload failed: " + e.toString());
            return false;
        }
    }

    Component.onCompleted: {
        DebugLogger.logNormal("SimpleDatabase", "Simple database manager created");
        getDatabase(); // Initialize immediately
    }
}