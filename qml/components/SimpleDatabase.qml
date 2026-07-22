import QtQuick 2.0
import QtQuick.LocalStorage 2.0
import "../js/DebugLogger.js" as DebugLogger

QtObject {
    id: simpleDb
    
    property var database: null
    property bool isInitialized: false
    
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
    
    // includeTasks has NO default on purpose: every caller states what it wants.
    // A default is exactly how task runs leak back into the chat list later.
    // - Claude Generated
    function loadConversations(includeTasks) {
        try {
            var db = getDatabase();
            var conversations = [];
            // COALESCE, not a bare comparison: kind is NULL for every conversation that
            // existed before this column, and NULL <> 'task' is NULL, not true.
            var taskFilter = includeTasks ? "" : "WHERE COALESCE(c.kind, 'chat') <> 'task' ";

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
                    "ORDER BY m2.timestamp DESC LIMIT 1) as last_model " +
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
                    conversations.push(row);
                }
            });
            
            DebugLogger.logInfo("SimpleDatabase", "Loaded " + conversations.length + " conversations with metadata");
            return conversations;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to load conversations: " + e.toString());
            // Fallback to simple query if enhanced query fails. The flag MUST be forwarded:
            // otherwise a transient error leaks task runs into the chat list.
            return loadConversationsSimple(includeTasks);
        }
    }

    function loadConversationsSimple(includeTasks) {
        try {
            var db = getDatabase();
            var conversations = [];
            var taskFilter = includeTasks ? "" : "WHERE COALESCE(kind, 'chat') <> 'task' ";

            db.readTransaction(function(tx) {
                var rs = tx.executeSql('SELECT * FROM conversations ' + taskFilter + 'ORDER BY id DESC');
                for (var i = 0; i < rs.rows.length; i++) {
                    var row = rs.rows.item(i);
                    // Add default metadata for compatibility
                    row.message_count = 0;
                    row.first_activity = Date.now();
                    row.last_activity = Date.now();
                    row.last_provider = null;
                    row.last_model = null;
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
    
    function deleteConversation(conversationId) {
        try {
            var db = getDatabase();

            db.transaction(function(tx) {
                tx.executeSql('DELETE FROM messages WHERE conversation_id = ?', [conversationId]);
                tx.executeSql('DELETE FROM conversations WHERE id = ?', [conversationId]);
            });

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
                        images_json: row.image_paths || "[]"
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
    
    function saveMessage(conversationId, role, message, providerAlias, modelName, imagePaths) {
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
                var rs = tx.executeSql('INSERT INTO messages (conversation_id, role, message, timestamp, provider_alias, model_name, image_paths) VALUES (?, ?, ?, ?, ?, ?, ?)',
                            [conversationId, role, message, timestamp, provider, model, pathsJson]);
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
    
    // --- Tasks ----------------------------------------------------------------
    // All methods follow the file's contract: synchronous, exceptions swallowed,
    // returning a sentinel (id | 0, bool, []). - Claude Generated

    function createTask(name, prompt, aliasId, model, webSearch, autoWebFetch) {
        try {
            var db = getDatabase();
            var taskId = 0;
            db.transaction(function(tx) {
                var rs = tx.executeSql(
                    'INSERT INTO tasks (name, prompt, provider_alias, model_name, web_search, auto_web_fetch, created_at, last_run_at, run_count) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [name, prompt, aliasId || null, model || null,
                     (webSearch === undefined ? -1 : webSearch),
                     (autoWebFetch === undefined ? -1 : autoWebFetch),
                     Date.now(), null, 0]);
                taskId = rs.insertId;
            });
            DebugLogger.logInfo("SimpleDatabase", "Created task with ID: " + taskId);
            return taskId;
        } catch (e) {
            DebugLogger.logError("SimpleDatabase", "Failed to create task: " + e.toString());
            return 0;
        }
    }

    function updateTask(taskId, name, prompt, aliasId, model, webSearch, autoWebFetch) {
        try {
            var db = getDatabase();
            db.transaction(function(tx) {
                tx.executeSql(
                    'UPDATE tasks SET name = ?, prompt = ?, provider_alias = ?, model_name = ?, web_search = ?, auto_web_fetch = ? WHERE id = ?',
                    [name, prompt, aliasId || null, model || null,
                     (webSearch === undefined ? -1 : webSearch),
                     (autoWebFetch === undefined ? -1 : autoWebFetch), taskId]);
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

    Component.onCompleted: {
        DebugLogger.logNormal("SimpleDatabase", "Simple database manager created");
        getDatabase(); // Initialize immediately
    }
}