# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Runs the to-do SQL texts of SimpleDatabase.qml against sqlite3 (the QML accessors themselves do not run here).
# Optional argument: the app root (default: the parent of this file's directory). Claude Generated
import os, re, sqlite3, sys
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
src = open(os.path.join(root, 'qml', 'components', 'SimpleDatabase.qml'), encoding='utf-8').read()
create = re.search(r"tx\.executeSql\('(CREATE TABLE IF NOT EXISTS todos \(.*?)'\s*\n\s*\+ '(.*?)'\s*\n\s*\+ '(.*?)'\);", src, re.S)
create_sql = ''.join(create.groups())
index_sql = re.search(r"tx\.executeSql\('(CREATE INDEX IF NOT EXISTS idx_todos_status[^']*)'\)", src).group(1)
# the bootstrap's per-column ALTERs of todos (try/catch each in QML; here: ignore "duplicate column")
todo_cols = re.findall(r"\['(\w+)', '(\w+)'\]", re.search(r"var todoCols = \[(.*?)\];", src, re.S).group(1))
def bootstrap():
    db.execute(create_sql); db.execute(index_sql)
    for name, typ in todo_cols:
        try: db.execute(f'ALTER TABLE todos ADD COLUMN {name} {typ}')
        except sqlite3.OperationalError as e: assert 'duplicate column' in str(e), e
block = re.search(r'readonly property var todoSql: \(\{(.*?)\n    \}\)', src, re.S).group(1)
sql = dict(re.findall(r'^\s*(\w+): "(.*)",?$', block, re.M))
print("statements:", len(sql), sorted(sql))
fails = 0
def check(name, cond, info=''):
    global fails
    if not cond: fails += 1
    print(('PASS ' if cond else 'FAIL ') + name + (f'  [{info}]' if info != '' else ''))

db = sqlite3.connect(':memory:')
db.row_factory = sqlite3.Row
# an "existing" database of an earlier version: other tables already there
db.execute('CREATE TABLE conversations (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT)')
db.execute("INSERT INTO conversations (name) VALUES ('old chat')")
# an old todos table with a row, before due_time/reminded_at existed
db.execute(create_sql)
db.execute("INSERT INTO todos (title, due, status, origin, done_proposed, created_at, updated_at) VALUES ('old', '2026-11-01', 'done', 'user', 0, 1, 1)")
for _ in range(2):   # bootstrap runs on every start: idempotent
    bootstrap()
check('old todo row kept', db.execute("SELECT COUNT(*) FROM todos WHERE title = 'old'").fetchone()[0] == 1)
db.execute("DELETE FROM todos")
check('bootstrap twice, old data kept', db.execute('SELECT COUNT(*) FROM conversations').fetchone()[0] == 1)
cols = [r[1] for r in db.execute('PRAGMA table_info(todos)')]
check('columns', cols == ['id','title','notes','due','status','origin','done_by','done_proposed','created_at','updated_at','done_at','source','due_time','reminded_at','conversation_id','done_conversation_id'], cols)
for k, v in sql.items():   # every statement compiles
    try: db.execute('EXPLAIN ' + v, [None] * v.count('?'))
    except Exception as e: check('compiles ' + k, False, e)
t = [1000]
def now(): t[0] += 1; return t[0]
def ins(title, due=None, status='open', origin='user', source=None, due_time=None):
    n = now(); return db.execute(sql['insert'], [title, None, due, due_time, status, origin, n, n, source]).lastrowid
a = ins('no date'); b = ins('later', '2026-12-30'); c = ins('overdue', '2026-12-01', origin='assistant')
d = ins('today', '2026-12-21'); e = ins('no date 2'); p = ins('proposed one', status='proposed', origin='assistant')
order = [r['title'] for r in db.execute(sql['listOpen'], [-1])]
check('open order: due asc, no date last, then age', order == ['overdue','today','later','no date','no date 2'], order)
check('limit', len(db.execute(sql['listOpen'], [2]).fetchall()) == 2)
check('proposed not in open', 'proposed one' not in order)
check('listProposed', [r['title'] for r in db.execute(sql['listProposed'], [-1])] == ['proposed one'])
cnt = dict(db.execute(sql['counts'], ['2026-12-21', '2026-12-21']).fetchone())
check('counts', cnt == {'open_count':5,'suggested_count':1,'overdue_count':1,'today_count':1,'done_count':0}, cnt)
# empty-string due counts as no date
db.execute("UPDATE todos SET due = '' WHERE id = ?", [e])
check("'' due sorts last", [r['title'] for r in db.execute(sql['listOpen'], [-1])][-1] in ('no date', 'no date 2'))
# assistant suggests done: status stays open
rc = db.execute(sql['setDoneProposed'], [1, now(), c]).rowcount
r = db.execute(sql['get'], [c]).fetchone()
check('setDoneProposed keeps open', rc == 1 and r['status'] == 'open' and r['done_proposed'] == 1)
check('listSuggestedDone', [x['id'] for x in db.execute(sql['listSuggestedDone'], [-1])] == [c])
check('setDoneProposed on proposed item: no row', db.execute(sql['setDoneProposed'], [1, now(), p]).rowcount == 0)
cnt = dict(db.execute(sql['counts'], ['2026-12-21', '2026-12-21']).fetchone())
check('suggested counts both kinds', cnt['suggested_count'] == 2, cnt)
# reject, propose again, accept
db.execute(sql['setDoneProposed'], [0, now(), c])
check('reject clears flag', db.execute(sql['get'], [c]).fetchone()['done_proposed'] == 0)
check('accept without proposal: no row', db.execute(sql['acceptDoneProposal'], [now(), now(), c]).rowcount == 0)
db.execute(sql['setDoneProposed'], [1, now(), c])
rc = db.execute(sql['acceptDoneProposal'], [now(), now(), c]).rowcount
r = db.execute(sql['get'], [c]).fetchone()
check('accept proposal -> done by assistant', rc == 1 and r['status'] == 'done' and r['done_by'] == 'assistant' and r['done_proposed'] == 0 and r['done_at'])
# user tick / untick
n = now(); db.execute(sql['setDone'], ['user', n, n, a])
r = db.execute(sql['get'], [a]).fetchone()
check('user ticks off', r['status'] == 'done' and r['done_by'] == 'user')
check('done order newest first', [x['id'] for x in db.execute(sql['listDone'], [-1])] == [a, c])
db.execute(sql['setOpen'], [now(), a])
r = db.execute(sql['get'], [a]).fetchone()
check('user unticks', r['status'] == 'open' and r['done_by'] is None and r['done_at'] is None)
check('setDone on proposed: no row', db.execute(sql['setDone'], ['user', 1, 1, p]).rowcount == 0)
# reopen (assistant) only from done
check('reopen open item: no row', db.execute(sql['reopen'], [now(), a]).rowcount == 0)
check('reopen done item', db.execute(sql['reopen'], [now(), c]).rowcount == 1 and db.execute(sql['get'], [c]).fetchone()['status'] == 'open')
# proposed: accept / dismiss
check('accept proposed', db.execute(sql['acceptProposed'], [now(), p]).rowcount == 1 and db.execute(sql['get'], [p]).fetchone()['status'] == 'open')
check('dismiss only proposed', db.execute(sql['dismissProposed'], [p]).rowcount == 0)
q = ins('to dismiss', status='proposed')
check('dismiss proposed deletes', db.execute(sql['dismissProposed'], [q]).rowcount == 1 and db.execute(sql['get'], [q]).fetchone() is None)
# update and delete
db.execute(sql['update'], ['new title', 'n', '2026-12-25', None, '2026-12-25', None, now(), b])
r = db.execute(sql['get'], [b]).fetchone()
check('update keeps status/origin/source', r['title'] == 'new title' and r['due'] == '2026-12-25' and r['status'] == 'open' and r['origin'] == 'user')
check('delete', db.execute(sql['remove'], [b]).rowcount == 1 and db.execute(sql['get'], [b]).fetchone() is None)

# --- due time and reminders (Claude Generated)
db.execute('DELETE FROM todos')
def g(i): return db.execute(sql['get'], [i]).fetchone()
def upd(i, due, tm, title='x'): db.execute(sql['update'], [title, None, due, tm, due, tm, now(), i])
t1 = ins('d1 18:00', '2026-12-21', due_time='18:00'); t2 = ins('d1 08:00', '2026-12-21', due_time='08:00')
t3 = ins('d1 none', '2026-12-21'); t4 = ins('d0 23:00', '2026-12-20', due_time='23:00'); t5 = ins('none')
t6 = ins('d1 empty time', '2026-12-21', due_time=''); t7 = ins('prop 07:00', '2026-12-21', status='proposed', due_time='07:00')
order = [r['title'] for r in db.execute(sql['listOpen'], [-1])]
check('timed by time within a day, untimed after, no date last', order == ['d0 23:00','d1 08:00','d1 18:00','d1 none','d1 empty time','none'], order)
check('insert leaves reminded_at NULL', g(t1)['reminded_at'] is None)
cand = [r['title'] for r in db.execute(sql['listReminders'])]
check('listReminders: open, date+time, not reminded', cand == ['d0 23:00','d1 08:00','d1 18:00'], cand)
check('markReminded', db.execute(sql['markReminded'], [5000, t1]).rowcount == 1 and g(t1)['reminded_at'] == 5000)
check('markReminded only once', db.execute(sql['markReminded'], [6000, t1]).rowcount == 0 and g(t1)['reminded_at'] == 5000)
check('markReminded not on proposed', db.execute(sql['markReminded'], [6000, t7]).rowcount == 0)
check('reminded left out', 'd1 18:00' not in [r['title'] for r in db.execute(sql['listReminders'])])
upd(t1, '2026-12-21', '18:00', 'renamed')
check('same date+time keeps reminded_at', g(t1)['reminded_at'] == 5000 and g(t1)['title'] == 'renamed')
upd(t1, '2026-12-21', '18:15')
check('new time resets', g(t1)['reminded_at'] is None and g(t1)['due_time'] == '18:15')
db.execute(sql['markReminded'], [5000, t1]); upd(t1, '2026-12-22', '18:15')
check('new date resets', g(t1)['reminded_at'] is None)
db.execute(sql['markReminded'], [5000, t1]); upd(t1, '2026-12-22', None)
check('time removed resets', g(t1)['reminded_at'] is None and g(t1)['due_time'] is None)
# NULL vs '' compare equal (COALESCE): an old row with due_time NULL edited with NULL keeps it
db.execute("UPDATE todos SET reminded_at = 7 WHERE id = ?", [t3]); upd(t3, '2026-12-21', None)
check("NULL time edited to NULL keeps reminded_at", g(t3)['reminded_at'] == 7)
db.execute(sql['markReminded'], [5000, t2]); n = now(); db.execute(sql['setDone'], ['user', n, n, t2])
check('done keeps reminded_at', g(t2)['reminded_at'] == 5000)
db.execute(sql['setOpen'], [now(), t2])
check('untick resets', g(t2)['reminded_at'] is None)
db.execute(sql['markReminded'], [5000, t2]); n = now(); db.execute(sql['setDone'], ['user', n, n, t2]); db.execute(sql['reopen'], [now(), t2])
check('reopen resets', g(t2)['reminded_at'] is None)
cnt = dict(db.execute(sql['counts'], ['2026-12-21', '2026-12-21']).fetchone())
check('counts ignore time', cnt['overdue_count'] == 1 and cnt['today_count'] == 3, cnt)
# --- origin of assistant items and "done today" of the action dashboard (Claude Generated)
db.execute('DELETE FROM todos')
o1 = ins('from chat 7', status='proposed', origin='assistant'); db.execute(sql['setOrigin'], [7, o1])
o2 = ins('no origin', status='proposed', origin='assistant')
check('setOrigin stores the chat', g(o1)['conversation_id'] == 7 and g(o2)['conversation_id'] is None)
o3 = ins('open one')
check('setDoneOrigin needs the suggestion', db.execute(sql['setDoneOrigin'], [9, o3]).rowcount == 0)
db.execute(sql['setDoneProposed'], [1, now(), o3])
check('setDoneOrigin stores the chat', db.execute(sql['setDoneOrigin'], [9, o3]).rowcount == 1 and g(o3)['done_conversation_id'] == 9)
db.execute(sql['acceptDoneProposal'], [9000, 9000, o3])
o4 = ins('ticked by user'); db.execute(sql['setDone'], ['user', 9500, 9500, o4])
o5 = ins('accepted earlier'); db.execute(sql['setDoneProposed'], [1, now(), o5]); db.execute(sql['acceptDoneProposal'], [100, 100, o5])
since = [r['id'] for r in db.execute(sql['listDoneAcceptedSince'], [9000, -1])]
check('listDoneAcceptedSince: only accepted suggestions since the time', since == [o3], since)
check('listDoneAcceptedSince: newest first, limit', [r['id'] for r in db.execute(sql['listDoneAcceptedSince'], [0, 1])] == [o3])
print('RESULT:', fails, 'failures')
sys.exit(1 if fails else 0)
