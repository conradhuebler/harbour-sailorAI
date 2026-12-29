#!/bin/bash
# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Claude Generated: runs every automated check of SailorAI on the desktop (no phone, no SDK).
# Run it before every RPM build (RUN_TESTS=1 scripts/build-rpm.sh does that first).
#
# Usage: scripts/run-tests.sh [-v] [--selftest]
#   -v          print the full output of every check, not only of failing ones
#   --selftest  feed the checks deliberately broken input (a planted duplicate handler in a temp copy
#               of qml/, the planted-duplicate fixture, a page without or with a portrait-only
#               orientation setting, a black JPEG) and verify that each is caught
# Needs: python3 (+ Pillow for the photo test), qml6, qmllint-qt5, lupdate6, cmp.
# Exit status: 0 when nothing failed; 1 otherwise. One summary line per check: PASS/FAIL/WARN/SKIP.
# What is NOT covered (anything that needs Sailfish Silica or the device): see tests/README.md.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT" || exit 1
VERBOSE=0
SELFTEST=0
for a in "$@"; do
  case "$a" in
    -v) VERBOSE=1 ;;
    --selftest) SELFTEST=1 ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

export QT_LOGGING_RULES="js.debug=true;qml.debug=true"
export QT_FORCE_STDERR_LOGGING=1
export QT_QPA_PLATFORM=offscreen
export QML_XHR_ALLOW_FILE_READ=1   # tests read local files (images) through XMLHttpRequest
TMP="$(mktemp -d "${TMPDIR:-/tmp}/sailorai-tests.XXXXXX")"
SERVER_PIDS=()
cleanup() {
  for p in "${SERVER_PIDS[@]}"; do kill "$p" 2>/dev/null; done
  rm -rf "$TMP"
}
trap cleanup EXIT

N_PASS=0; N_FAIL=0; N_WARN=0; N_SKIP=0
SUMMARY=()
report() {   # report STATUS NAME DETAIL [LOGFILE]
  local st="$1" name="$2" detail="$3" log="${4:-}"
  case "$st" in
    PASS) N_PASS=$((N_PASS + 1)) ;;
    FAIL) N_FAIL=$((N_FAIL + 1)) ;;
    WARN) N_WARN=$((N_WARN + 1)) ;;
    SKIP) N_SKIP=$((N_SKIP + 1)) ;;
  esac
  local line
  line="$(printf '[%s] %-34s %s' "$st" "$name" "$detail")"
  echo "$line"
  SUMMARY+=("$line")
  if [ -n "$log" ] && [ -s "$log" ] && { [ "$st" = FAIL ] || [ "$VERBOSE" = 1 ]; }; then
    tail -n 40 "$log" | sed 's/^/      /'
  fi
}
have() { command -v "$1" >/dev/null 2>&1; }
free_port() { python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()'; }
wait_port() {  # wait until 127.0.0.1:$1 accepts connections (max 5 s)
  python3 - "$1" <<'EOF'
import socket, sys, time
for _ in range(50):
    try:
        socket.create_connection(("127.0.0.1", int(sys.argv[1])), 0.2).close(); sys.exit(0)
    except OSError:
        time.sleep(0.1)
sys.exit(1)
EOF
}
APP_QML_FILES() { find "${1:-qml}" -name '*.qml' -not -path "${1:-qml}/modules/*" | sort; }

# ---------------------------------------------------------------- checks (each: name, then args)

# 1. Duplicate members in one QML object scope (white screen / "page loading failed"; qmllint misses it)
check_duplicates() {  # [qml dir]
  local dir="${1:-qml}" log="$TMP/dupscan.log"
  python3 tests/dupscan.py --tree "$dir" > "$log" 2>&1
  local rc=$?
  python3 tests/dupscan.py tests/qml/*.qml tests/notifications/*.qml tests/notifications/mocks/*.qml tests/calendar/*.qml tests/calendar/imports/org/nemomobile/calendar/*.qml tests/mail/*.qml tests/mail/imports/Nemo/Email/*.qml tests/fixtures/dup_clean.qml >> "$log" 2>&1 || rc=1
  if [ $rc -eq 0 ]; then report PASS "QML duplicate members" "$(grep -m1 '^dupscan:' "$log")" "$log"
  else report FAIL "QML duplicate members" "$(grep -c ': duplicate \|PARSE ERROR' "$log") finding(s)" "$log"; fi
}

# 2. Syntax of every app QML and JS file (vendored qml/modules excluded)
check_qmllint() {
  if ! have qmllint-qt5; then report SKIP "qmllint-qt5" "qmllint-qt5 not installed"; return; fi
  local log="$TMP/qmllint.log" bad=0 n=0 f
  : > "$log"
  for f in $(APP_QML_FILES) qml/js/*.js api-abstraction-layer/src/js/*.js; do
    n=$((n + 1))
    if ! qmllint-qt5 "$f" >> "$log" 2>&1; then bad=$((bad + 1)); echo "ERROR: $f" >> "$log"; fi
  done
  if [ $bad -eq 0 ]; then report PASS "qmllint-qt5 syntax" "$n files, 0 errors" "$log"
  else report FAIL "qmllint-qt5 syntax" "$bad of $n files with syntax errors" "$log"; fi
}

# 3. Translations: valid XML, no unfinished de/fr/fi, no qsTr string missing from the .ts
check_translations() {
  local log="$TMP/translations.log"
  if python3 tests/translations_check.py > "$log" 2>&1; then
    report PASS "translations" "$(grep -o '[0-9]* source texts, [0-9]* new' "$log"); 0 unfinished" "$log"
  else report FAIL "translations" "see below" "$log"; fi
}

# 4. Shared JS copies (qml/js and api-abstraction-layer/src/js) must stay identical
check_js_copies() {
  local f bad=""
  # DebugLogger.js included since Dec 23, 2026 (the sink hook is optional in both). Claude Generated
  for f in ApiAbstraction AliasManager EndpointBuilder ConfigLoader DebugLogger; do
    cmp -s "qml/js/$f.js" "api-abstraction-layer/src/js/$f.js" || bad="$bad $f.js"
  done
  if [ -z "$bad" ]; then report PASS "shared JS copies identical" "ApiAbstraction, AliasManager, EndpointBuilder, ConfigLoader, DebugLogger"
  else report FAIL "shared JS copies identical" "differ:$bad"; fi
}

# 5. Static checks for regressions seen on the device
check_static() {
  local hits
  hits="$(grep -rn 'ChatPage\.qml"' qml --include='*.qml' --include='*.js' | grep -v '^qml/modules/' \
          | grep -v '^qml/harbour-sailorAI.qml:.*pageUrl: Qt.resolvedUrl("pages/ChatPage.qml")')"
  if [ -z "$hits" ]; then report PASS "chats only via app.openChat" "no ChatPage.qml URL outside the registry"
  else echo "$hits" > "$TMP/static1.log"; report FAIL "chats only via app.openChat" "ChatPage.qml pushed by URL" "$TMP/static1.log"; fi
  hits="$(grep -rn 'BackgroundActivity' qml --include='*.qml' --include='*.js' | grep -v '^qml/modules/' | grep -v '^\S*:\s*//')"
  if [ -z "$hits" ]; then report PASS "no BackgroundActivity" "the device only has BackgroundJob"
  else echo "$hits" > "$TMP/static2.log"; report FAIL "no BackgroundActivity" "the device only has BackgroundJob" "$TMP/static2.log"; fi
  if grep -q '^Permissions=.*\bPrivileged\b' harbour-sailorAI.desktop; then
    report PASS ".desktop Permissions" "contains Privileged"
  else report FAIL ".desktop Permissions" "Privileged missing (calendar/mail/accounts read 0 items)"; fi
  # one version in the spec, the yaml, the About page and a section of CHANGELOG.md (the release workflow needs the tag to match)
  local v_spec v_yaml v_about
  v_spec="$(awk '/^Version:/{print $2}' rpm/harbour-sailorAI.spec)"
  v_yaml="$(awk '/^Version:/{print $2}' rpm/harbour-sailorAI.yaml)"
  v_about="$(grep -o 'arg("[0-9.]*")' qml/pages/AboutPage.qml | head -1 | sed 's/arg("\(.*\)")/\1/')"
  if [ -n "$v_spec" ] && [ "$v_spec" = "$v_yaml" ] && [ "$v_spec" = "$v_about" ] && awk -v v="$v_spec" '/^## /{if ($2==v) f=1} END{exit !f}' CHANGELOG.md; then
    report PASS "version consistency" "spec = yaml = About = $v_spec, CHANGELOG.md has its section"
  else report FAIL "version consistency" "spec=$v_spec yaml=$v_yaml about=$v_about, or CHANGELOG.md lacks a section for the spec version"; fi
  if grep -q '^Permissions=.*\bAppLaunch\b' harbour-sailorAI.desktop; then
    report PASS ".desktop AppLaunch" "the app may start/stop user services (on-device server)"
  else report FAIL ".desktop AppLaunch" "AppLaunch missing (start/stop of bmoe-server.service)"; fi
  # systemd unit of the on-device server: default text, options, refused input; writes nothing. Claude Generated
  local unit=scripts/install-bmoe-unit.sh
  if bash $unit --print 2>&1 | diff - tests/fixtures/bmoe-server.service > "$TMP/unit.log" 2>&1 \
     && bash $unit --print --ctx 8192 --port 9000 --model a.gguf | grep -q -- '--port 9000 .*models/a.gguf -c 8192 ' \
     && ! bash $unit --print --model 'a b' >> "$TMP/unit.log" 2>&1 && ! bash $unit --print --ctx x >> "$TMP/unit.log" 2>&1; then
    report PASS "bmoe-server unit text" "matches the fixture; options applied, bad input refused"
  else report FAIL "bmoe-server unit text" "install-bmoe-unit.sh --print" "$TMP/unit.log"; fi
  # Action dashboard: one function per decision. A page or component that decides a to-do
  # suggestion or a proposal card calls the app (harbour-sailorAI.qml), never the database or
  # Proposals.js itself, so the chat card, the To-dos tab and the dashboard cannot drift apart.
  # Claude Generated
  hits="$(grep -rnE 'acceptProposedTodo|dismissProposedTodo|acceptTodoDoneProposal|rejectTodoDoneProposal|setProposalStatus|dismissProposal\(simpleDb|LLMApi\.dismissProposal|acceptProposalAny|acceptEventProposal|acceptEventChangeProposal|acceptNoteProposal|updateNoteProposal|acceptNoteChangeProposal|updateNoteChangeProposal|acceptMailDraftProposal|updateMailDraftProposal' \
          qml/pages qml/components qml/dialogs qml/cover --include='*.qml' \
          | grep -v '^qml/components/SimpleDatabase.qml:' | grep -v '^\S*:\s*//')"
  if [ -z "$hits" ]; then report PASS "decisions only via the app" "no page decides a to-do suggestion or a proposal by itself"
  else echo "$hits" > "$TMP/static4.log"; report FAIL "decisions only via the app" "a page calls a decision accessor directly" "$TMP/static4.log"; fi
}

# 5b. Orientation: every Page/Dialog sets allowedOrientations: Orientation.All, except the two
#     portrait-only camera pages (a Silica page is portrait-only by default). Claude Generated
check_orientation() {  # [qml dir]
  local dir="${1:-qml}" log="$TMP/orientation.log"
  if python3 tests/orientation_check.py "$dir" > "$log" 2>&1; then
    report PASS "page orientation" "$(grep -o '[0-9]* files' "$log"): all orientations, 2 camera pages portrait" "$log"
  else report FAIL "page orientation" "$(grep -c '^'"$dir"'/' "$log") finding(s)" "$log"; fi
}

# 6a. Compile check of QML files that need no device module; the rest is listed as not covered
check_load() {
  if ! have qml6; then report SKIP "QML compile (qml6)" "qml6 not installed"; return; fi
  local f ok=() skipped=0
  for f in $(APP_QML_FILES); do
    if grep -qE '^import (Sailfish|Nemo|org\.nemomobile|Amber)' "$f"; then skipped=$((skipped + 1)); else ok+=("$ROOT/$f"); fi
  done
  local log="$TMP/load.log"
  timeout 60 qml6 -platform offscreen tests/qml/load_components.qml -- "${ok[@]}" > "$log" 2>&1
  if grep -q '^qml: RESULT: 0 failures' "$log"; then
    report PASS "QML compile (qml6)" "${#ok[@]} files compile; $skipped not covered: need Sailfish/Nemo (device)" "$log"
  else report FAIL "QML compile (qml6)" "$(grep -c 'LOAD ERROR' "$log") file(s) do not compile" "$log"; fi
}

# 6b. JS/logic tests (headless QML). Pass = exit 0 and a "RESULT: 0 failures" line.
run_qml_test() {  # name file [port]
  local name="$1" file="$2" port="${3:-}" log="$TMP/$1.log"
  if [ -n "$port" ]; then timeout 90 qml6 -platform offscreen "$file" -- --port "$port" > "$log" 2>&1
  else timeout 90 qml6 -platform offscreen "$file" > "$log" 2>&1; fi
  local rc=$?
  local res; res="$(grep -oE 'RESULT: [0-9]+ failures' "$log" | tail -1)"
  local checks; checks="$(grep -cE '^qml: (PASS|ok:)' "$log")"
  grep -qE 'passes=[0-9]+' "$log" && checks="$(grep -oE 'passes=[0-9]+' "$log" | tail -1 | cut -d= -f2)"
  if [ $rc -eq 0 ] && [ "$res" = "RESULT: 0 failures" ] && ! grep -v "LLMApi: Exception encoding .*does-not-exist" "$log" | grep -qE "ReferenceError|TypeError|SyntaxError"; then
    report PASS "$name" "0 failures${checks:+ ($checks checks logged)}" "$log"
  else report FAIL "$name" "${res:-no RESULT line} (exit $rc)" "$log"; fi
}
start_server() {  # script port [args...] -> registers the pid
  local script="$1" port="$2"; shift 2
  python3 "$script" "$port" "$@" > "$TMP/server-$port.log" 2>&1 &
  SERVER_PIDS+=($!)
  wait_port "$port"
}
check_logic_tests() {
  if ! have qml6; then report SKIP "JS/logic tests" "qml6 not installed"; return; fi
  run_qml_test "compaction" tests/qml/compaction_test.qml
  run_qml_test "todo tools" tests/qml/todo_test.qml
  # debug level 0 stays 0, sink keeps level 2, abstraction-layer copy (Claude Generated)
  run_qml_test "debug level + DebugLogger copies" tests/qml/debuglogger_test.qml
  local log="$TMP/todo_sql.log"
  if python3 tests/todo_sql_check.py > "$log" 2>&1; then report PASS "todo SQL (sqlite3)" "$(grep -o 'RESULT:.*' "$log")" "$log"
  else report FAIL "todo SQL (sqlite3)" "$(grep -o 'RESULT:.*' "$log")" "$log"; fi
  run_qml_test "todo due time + reminders" tests/qml/todo_reminders_test.qml
  # real SimpleDatabase.qml on LocalStorage: needs its own data dir
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "todo database (due time)" tests/qml/todo_db_test.qml
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "todo tool over real database" tests/qml/todo_tool_db_test.qml
  run_qml_test "mail watch rules" tests/qml/mailwatch_test.qml
  run_qml_test "chat folder access" tests/qml/chatfolders_test.qml
  run_qml_test "chat page registry" tests/qml/chat_registry_test.qml
  # scheduler decision (background start, decision "A") + tasks.background on the real database (Claude Generated)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "task scheduling (background start)" tests/qml/task_scheduling_test.qml
  # interaction hints: the key list against the pages and the reset (Claude Generated)
  run_qml_test "hints: keys, pages, reset" tests/qml/hints_test.qml
  # messages and chats: conversion, sharing, variants, deletes, chat tools, partial answers (docs/CHAT_MODEL.md, Claude Generated)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "chats and messages (conversion, sharing)" tests/qml/chat_model_test.qml
  # the page's branch/regenerate/variant functions and PartialSaver.qml over the real database (Claude Generated)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "branch, regenerate, partial answers" tests/qml/chat_branch_test.qml
  run_qml_test "photos in follow-ups (history)" tests/qml/history_images_test.qml
  run_qml_test "calendar_create: chosen calendar only" tests/qml/calendar_write_test.qml
  # proposal cards: real SimpleDatabase.qml (own data dir), ask mode, accept/dismiss/change (mock calendar)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "proposal cards (ask mode, accept once)" tests/qml/proposals_test.qml
  # note proposals (memory_propose): rules at proposal and accept time, real SimpleDatabase.qml (Claude Generated)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "note proposals (propose, save once, limits)" tests/qml/memory_proposals_test.qml
  # changes of notes (memory_update / memory_remove, kinds note_update/note_remove/note_merge): tools and accept paths on the real SimpleDatabase.qml (Claude Generated)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "note changes (update, remove, merge, stale)" tests/qml/memory_changes_test.qml
  # note audit: js/MemoryAudit.js (request, chunks, parser) and components/NoteAuditJob.qml with a fake model (Claude Generated)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "note audit (prompt, parser, job)" tests/qml/memory_audit_test.qml
  # note selection (js/MemorySelect.js), note format reader/writer, memory_search, model-pick parsing (Claude Generated)
  run_qml_test "note selection + memory_search" tests/qml/memory_select_test.qml
  # action dashboard: js/ReviewLogic.js + the origin columns and "decided today" queries of the real database (Claude Generated)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "action dashboard (order, origin, done today)" tests/qml/review_test.qml
  # changing/deleting events: tools with a mock calendar, proposal kinds on the real database
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "calendar_update + calendar_delete (scope, ask, accept once)" tests/qml/calendar_modify_test.qml
  # real CalendarNotebooks/CalendarAccess against a stub org.nemomobile.calendar module
  QML_IMPORT_PATH="$ROOT/tests/calendar/imports" run_qml_test "calendar list, create, update, remove (stub Nemo calendar)" tests/calendar/calendar_access_test.qml
  # mail drafts (mail_draft): tool checks and reply prefill (mock mail), proposal rows on the real database,
  # accept once with a mock writer, review rows (Claude Generated, Dec 23, 2026)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "mail drafts (propose, prefill, save once)" tests/qml/mail_draft_test.qml
  # the real MailDraftWriter.qml against a stub Nemo.Email module; never sends (Claude Generated)
  XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" QML_IMPORT_PATH="$ROOT/tests/mail/imports" run_qml_test "mail draft writer (stub Nemo.Email)" tests/mail/mail_draft_writer_test.qml
  # notifications + mail watch: the real components with stub Nemo modules and mocks in a temp tree
  local nt="$TMP/notif/qml"
  mkdir -p "$nt/components" "$nt/js"
  cp qml/components/NotificationService.qml qml/components/MailWatcher.qml tests/notifications/mocks/MailAccess.qml "$nt/components/"
  cp qml/js/MailWatch.js qml/js/DebugLogger.js tests/notifications/mocks/LLMApi.js tests/notifications/mocks/MockMail.js "$nt/js/"
  cp tests/notifications/notifications_test.qml "$nt/"
  QML_IMPORT_PATH="$ROOT/tests/notifications/imports" run_qml_test "notifications + mail watcher" "$nt/notifications_test.qml"
  local p
  p="$(free_port)"
  if start_server tests/qml/mock_provider_server.py "$p" "$TMP/provider-requests.log"; then
    run_qml_test "context window (mock server)" tests/qml/context_window_e2e_test.qml "$p"
  else report FAIL "context window (mock server)" "mock server did not start" "$TMP/server-$p.log"; fi
  # on-device server: provider type "local", economy mode, LocalServerStatus.qml (Claude Generated)
  p="$(free_port)"
  if start_server tests/qml/mock_local_server.py "$p"; then
    run_qml_test "on-device server (mock bmoe-server)" tests/qml/local_model_test.qml "$p"
  else report FAIL "on-device server (mock bmoe-server)" "mock server did not start" "$TMP/server-$p.log"; fi
  # streamed rounds of the tool loop, reader functions, numbers of the status line (Claude Generated)
  p="$(free_port)"
  if start_server tests/qml/mock_stream_server.py "$p"; then
    run_qml_test "tool loop streaming (mock server)" tests/qml/tool_stream_test.qml "$p"
  else report FAIL "tool loop streaming (mock server)" "mock server did not start" "$TMP/server-$p.log"; fi
  # the model's thinking: <think> splitter, fields per provider, messages.thinking, never sent back (Claude Generated)
  p="$(free_port)"
  if start_server tests/qml/mock_stream_server.py "$p"; then
    XDG_DATA_HOME="$(mktemp -d "$TMP/xdg.XXXXXX")" run_qml_test "thinking (stream, database, history)" tests/qml/thinking_test.qml "$p"
  else report FAIL "thinking (stream, database, history)" "mock server did not start" "$TMP/server-$p.log"; fi
  # options "Thinking" and "Maximum answer length" of a local alias: request fields, refused fields, length error (Claude Generated)
  p="$(free_port)"
  if start_server tests/qml/mock_stream_server.py "$p"; then
    run_qml_test "on-device server: thinking + answer length" tests/qml/local_thinking_test.qml "$p"
  else report FAIL "on-device server: thinking + answer length" "mock server did not start" "$TMP/server-$p.log"; fi
  p="$(free_port)"
  if start_server tests/qml/mock_webdav_server.py "$p"; then
    run_qml_test "folder_write guard (mock DAV)" tests/qml/folder_write_test.qml "$p"
  else report FAIL "folder_write guard (mock DAV)" "mock server did not start" "$TMP/server-$p.log"; fi
}

# 7. Photo resize (ChatPage.resizeImageFile) must give a scaled, non-black picture
check_resize() {
  if ! have qml6; then report SKIP "photo resize" "qml6 not installed"; return; fi
  local log="$TMP/resize.log"
  python3 tests/resize_test.py > "$log" 2>&1
  local rc=$?
  local d; d="$(grep -o 'output: .*' "$log" | head -1)"
  if [ $rc -eq 0 ]; then
    report PASS "photo resize (ChatPage code)" "${d#output: }" "$log"
    if grep -q 'negative control OK' "$log"; then report PASS "photo resize: Canvas control" "rejected Canvas.drawImage path is flagged black"
    else report SKIP "photo resize: Canvas control" "$(grep -o 'SKIP negative control: .*' "$log" | cut -c1-90)"; fi
  elif [ $rc -eq 77 ]; then report SKIP "photo resize (ChatPage code)" "$(head -1 "$log")"
  else report FAIL "photo resize (ChatPage code)" "see below" "$log"; fi
  # first send of a photo: JPEG scaled from the file, cached for follow-ups (Claude Generated)
  log="$TMP/photo_send.log"
  python3 tests/photo_send_test.py > "$log" 2>&1
  rc=$?
  if [ $rc -eq 0 ]; then report PASS "photo send: scale from file, cache" "JPEG scaled from the file; cache hit; PNG/original keep old path" "$log"
  elif [ $rc -eq 77 ]; then report SKIP "photo send: scale from file, cache" "$(grep -m1 SKIP "$log")"
  else report FAIL "photo send: scale from file, cache" "see below" "$log"; fi
}

# ---------------------------------------------------------------- self-test
# Each case runs a normal check on broken input; the check must FAIL. Its output is shown indented.
selftest_case() {  # name command...
  local name="$1"; shift
  local f0=$N_FAIL p0=$N_PASS n0=${#SUMMARY[@]}
  echo "  -- $name (expected: FAIL)"
  "$@" > "$TMP/selftest-case.log" 2>&1
  sed 's/^/     /' "$TMP/selftest-case.log"
  local caught=$((N_FAIL - f0))
  # the expected failure is not a failure of the self-test: undo its counting
  N_FAIL=$f0; N_PASS=$p0; SUMMARY=("${SUMMARY[@]:0:$n0}")
  if [ "$caught" -gt 0 ]; then report PASS "selftest: $name" "caught"
  else report FAIL "selftest: $name" "NOT caught"; fi
}
run_selftest() {
  echo "Self-test: the checks must fail on deliberately broken input"
  # a) a duplicate onIsGeneratingChanged planted into a temp copy of qml/
  cp -r qml "$TMP/qml-planted"
  python3 - "$TMP/qml-planted/pages/ChatPage.qml" <<'EOF'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
s = s.replace('\n    onIsGeneratingChanged: {', '\n    onIsGeneratingChanged: console.log("planted")\n    onIsGeneratingChanged: {', 1)
open(p, 'w', encoding='utf-8').write(s)
EOF
  selftest_case "duplicate handler in ChatPage copy" check_duplicates "$TMP/qml-planted"
  # a2) orientation: a page that lost its allowedOrientations line, and a page set to portrait
  mkdir -p "$TMP/qml-orient1/pages" "$TMP/qml-orient2/pages"
  grep -v 'allowedOrientations' qml/pages/SettingsPage.qml > "$TMP/qml-orient1/pages/SettingsPage.qml"
  selftest_case "page without allowedOrientations" check_orientation "$TMP/qml-orient1"
  sed 's/allowedOrientations: Orientation.All/allowedOrientations: Orientation.Portrait/' qml/pages/TasksPage.qml > "$TMP/qml-orient2/pages/TasksPage.qml"
  selftest_case "page restricted to portrait" check_orientation "$TMP/qml-orient2"
  # b) the planted fixture: exactly the 3 planted duplicates (function, handler, id)
  local out; out="$(python3 tests/dupscan.py tests/fixtures/dup_planted.qml)"
  echo "$out" | sed 's/^/     /'
  if [ "$(echo "$out" | grep -c 'duplicate member: function resizeImageFile\|duplicate handler: onIsGeneratingChanged\|duplicate id: child')" = 3 ] \
     && echo "$out" | grep -q '1 files, 3 duplicates'; then
    report PASS "selftest: fixture fn/handler/id" "3 of 3 planted duplicates found"
  else report FAIL "selftest: fixture fn/handler/id" "planted duplicates not all found"; fi
  # c) qml6 itself refuses the fixture (proves the planted members are real load errors)
  if have qml6; then
    timeout 30 qml6 -platform offscreen tests/qml/load_components.qml -- "$ROOT/tests/fixtures/dup_planted.qml" > "$TMP/selftest-load.log" 2>&1
    if grep -q 'LOAD ERROR' "$TMP/selftest-load.log"; then
      report PASS "selftest: qml6 refuses fixture" "$(grep -o 'Property value set multiple times' "$TMP/selftest-load.log" | head -1)"
    else report FAIL "selftest: qml6 refuses fixture" "fixture compiled" "$TMP/selftest-load.log"; fi
  fi
  # d) the photo check on a black JPEG
  if python3 -c 'from PIL import Image; Image.new("RGB", (1280, 960)).save("'"$TMP"'/black.jpg")' 2>/dev/null; then
    python3 tests/resize_test.py --check "$TMP/black.jpg" > "$TMP/selftest-black.log" 2>&1
    local rc=$?
    sed 's/^/     /' "$TMP/selftest-black.log"
    if [ $rc -ne 0 ]; then report PASS "selftest: black JPEG flagged" "image check fails as it should"
    else report FAIL "selftest: black JPEG flagged" "black image passed the check"; fi
  else report SKIP "selftest: black JPEG flagged" "Pillow missing"; fi
}

# ---------------------------------------------------------------- main
echo "SailorAI checks ($(git rev-parse --short HEAD 2>/dev/null || echo no-git)$(git diff --quiet 2>/dev/null || echo ' dirty'))"
if [ "$SELFTEST" = 1 ]; then
  run_selftest
else
  check_duplicates
  check_qmllint
  check_translations
  check_js_copies
  check_static
  check_orientation
  check_load
  check_logic_tests
  check_resize
fi

echo
echo "Summary: $N_PASS passed, $N_FAIL failed, $N_WARN warnings, $N_SKIP skipped"
[ "$SELFTEST" = 1 ] || echo "Not covered (needs Silica / the device): pages and dialogs, page navigation, real camera/share/calendar/mail/D-Bus, Qt 5 rendering. See tests/README.md."
[ $N_FAIL -eq 0 ]
