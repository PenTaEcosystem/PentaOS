// Lưu lịch sử chat + dự án (SQLite qua QtQuick.LocalStorage).
.pragma library
.import QtQuick.LocalStorage as Sql

var db = null
function open() {
    if (db) return db
    db = Sql.LocalStorage.openDatabaseSync("PentaAI", "1.0", "PentaAI chats", 100000000)
    db.transaction(function (tx) {
        tx.executeSql("CREATE TABLE IF NOT EXISTS projects(id TEXT PRIMARY KEY, name TEXT, path TEXT, created INTEGER)")
        tx.executeSql("CREATE TABLE IF NOT EXISTS chats(id TEXT PRIMARY KEY, title TEXT, project TEXT, provider TEXT, model TEXT, session TEXT, cwd TEXT, messages TEXT, updated INTEGER)")
        tx.executeSql("CREATE TABLE IF NOT EXISTS agents(id TEXT PRIMARY KEY, data TEXT, updated INTEGER)")
        tx.executeSql("CREATE TABLE IF NOT EXISTS flows(id TEXT PRIMARY KEY, data TEXT, updated INTEGER)")
        tx.executeSql("CREATE TABLE IF NOT EXISTS runs(id TEXT PRIMARY KEY, data TEXT, created INTEGER)")
    })
    return db
}
function rows(sql, args) {
    var out = []
    open().readTransaction(function (tx) {
        var r = tx.executeSql(sql, args || [])
        for (var i = 0; i < r.rows.length; i++) out.push(r.rows.item(i))
    })
    return out
}
function exec(sql, args) { open().transaction(function (tx) { tx.executeSql(sql, args || []) }) }
function uid() { return Date.now().toString(36) + Math.random().toString(36).slice(2, 7) }

// ---- đoạn chat ----
function chats(project) {
    if (project === undefined)
        return rows("SELECT id, title, project, updated FROM chats ORDER BY updated DESC LIMIT 300")
    return rows("SELECT id, title, project, updated FROM chats WHERE project = ? ORDER BY updated DESC", [project])
}
function getChat(id) { var r = rows("SELECT * FROM chats WHERE id = ?", [id]); return r.length ? r[0] : null }
function saveChat(c) {
    exec("INSERT OR REPLACE INTO chats(id, title, project, provider, model, session, cwd, messages, updated) VALUES(?,?,?,?,?,?,?,?,?)",
         [c.id, c.title, c.project || "", c.provider || "", c.model || "", c.session || "", c.cwd || "",
          JSON.stringify(c.messages || []), Date.now()])
}
function renameChat(id, title) { exec("UPDATE chats SET title = ? WHERE id = ?", [title, id]) }
function moveChat(id, project) { exec("UPDATE chats SET project = ? WHERE id = ?", [project, id]) }
function deleteChat(id) { exec("DELETE FROM chats WHERE id = ?", [id]) }
function clearChats() { exec("DELETE FROM chats") }
function searchChats(q) {
    var l = "%" + q + "%"
    return rows("SELECT id, title, project, updated FROM chats WHERE title LIKE ? OR messages LIKE ? ORDER BY updated DESC LIMIT 50", [l, l])
}

// ---- dự án ----
function projects() {
    return rows("SELECT p.*, (SELECT COUNT(*) FROM chats c WHERE c.project = p.id) AS n FROM projects p ORDER BY created DESC")
}
function getProject(id) { var r = rows("SELECT * FROM projects WHERE id = ?", [id]); return r.length ? r[0] : null }
function addProject(name, path) {
    var id = uid()
    exec("INSERT INTO projects(id, name, path, created) VALUES(?,?,?,?)", [id, name, path, Date.now()])
    return id
}
function deleteProject(id) {   // các đoạn chat được giữ lại, chỉ ra khỏi dự án
    exec("UPDATE chats SET project = '' WHERE project = ?", [id])
    exec("DELETE FROM projects WHERE id = ?", [id])
}

// ---- Agent Flow (lưu dạng JSON) ----
function _list(table, order) {
    return rows("SELECT data FROM " + table + " ORDER BY " + order + " DESC").map(function (r) { return JSON.parse(r.data) })
}
function agents() { return _list("agents", "updated") }
function saveAgent(a) { if (!a.id) a.id = uid(); exec("INSERT OR REPLACE INTO agents(id, data, updated) VALUES(?,?,?)", [a.id, JSON.stringify(a), Date.now()]); return a.id }
function deleteAgent(id) { exec("DELETE FROM agents WHERE id = ?", [id]) }
function flows() { return _list("flows", "updated") }
function saveFlow(f) { if (!f.id) f.id = uid(); exec("INSERT OR REPLACE INTO flows(id, data, updated) VALUES(?,?,?)", [f.id, JSON.stringify(f), Date.now()]); return f.id }
function deleteFlow(id) { exec("DELETE FROM flows WHERE id = ?", [id]) }
function runs() { return rows("SELECT data FROM runs ORDER BY created DESC LIMIT 50").map(function (r) { return JSON.parse(r.data) }) }
function saveRun(r) { exec("INSERT OR REPLACE INTO runs(id, data, created) VALUES(?,?,?)", [r.id, JSON.stringify(r), r.created || Date.now()]) }
function deleteRun(id) { exec("DELETE FROM runs WHERE id = ?", [id]) }
