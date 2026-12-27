#!/usr/bin/env bash
# Tests for common/rex/bin/agent-status and agent-msg, mainly -S HOST. Stubs
# `rex`, so no Rex server and no network, and `sleep`, so no waiting.
#
#   common/rex/test/agent-host.sh
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
B="$(mktemp -d "${TMPDIR:-/tmp}/agent-host-test.XXXXXX")" || exit 1
trap 'rm -rf "$B"' EXIT
PASS=0; FAIL=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; PASS=$((PASS+1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; FAIL=$((FAIL+1)); }
hd()  { printf '\n\033[1m== %s\033[0m\n' "$1"; }
command -v jq >/dev/null 2>&1 || PATH="$PATH:/opt/homebrew/bin"
command -v jq >/dev/null 2>&1 || { echo "agent-host.sh: needs jq" >&2; exit 1; }

# Stub rex: records its argv, one call per line with a | after each argument.
# The host `away` never answers. block:m is agent-msg's target: in STUB_STATE
# until Enter is pressed, then working for one look, then done.
mkdir -p "$B/stub"
cat > "$B/stub/rex" <<'EOF'
#!/bin/bash
{ printf '%s|' "$@"; echo; } >> "$STUB_DIR/calls"
if [ "$1" = -S ]; then
  [ "$2" != away ] || { echo "Error: connecting to Rex server: $2" >&2; exit 1; }
  shift 2
fi
rec() {  # rec STATE APP KIND MSG UPDATED_AT
  printf '{"records":[{"state":"%s","app":"%s","effective_app":"%s","kind":"%s","msg":"%s","updated_at":"%s"}]}\n' \
    "$1" "$2" "$2" "$3" "$4" "$5"
}
case "$*" in
  ls|"ls --json") echo '{"sessions":[{"session_id":"session:a","label":"alpha"},{"session_id":"session:b","label":"beta"}]}' ;;
  "api call -s session:a session.view {}") echo '{"windows":[{"window_id":"window:a","label":"build"}]}' ;;
  "api call -s session:b session.view {}") echo '{"windows":[{"window_id":"window:b","label":"review"}]}' ;;
  "block ls -s session:a --json")
    echo '{"blocks":[{"block_id":"block:a1","label":"worker","window_id":"window:a"},
      {"block_id":"block:a2","label":null,"window_id":"window:a"},
      {"block_id":"block:a3","label":"shell","window_id":"window:a"}]}' ;;
  "block ls -s session:b --json") echo '{"blocks":[{"block_id":"block:b1","label":"reviewer","window_id":"window:b"}]}' ;;
  "block call "*"-b block:a1 program_status") rec working claude-code "" "running tests" t0 ;;
  "block call "*"-b block:a2 program_status") rec done codex "" "" t0 ;;
  "block call "*"-b block:a3 program_status") echo '{"records":[]}' ;;
  "block call "*"-b block:b1 program_status") rec blocked codex permission "Allow command?" t0 ;;
  "block call -b block:m program_status")
    if [ ! -e "$STUB_DIR/entered" ]; then rec "$STUB_STATE" codex "" "" t0
    elif [ ! -e "$STUB_DIR/looked" ]; then : > "$STUB_DIR/looked"; rec working codex "" "" t1
    else rec done codex "" "" t2; fi ;;
  "send -b block:m "*) ;;
  "send-key -b block:m enter") : > "$STUB_DIR/entered" ;;
  "capture -b block:m --trim") printf 'the question\n\nthe reply\n' ;;
  *) echo "stub rex: unexpected call: $*" >&2; exit 99 ;;
esac
EOF
cat > "$B/stub/sleep" <<'EOF'
#!/bin/bash
echo "$1" >> "$STUB_DIR/sleeps"
EOF
chmod +x "$B/stub/rex" "$B/stub/sleep"

run() {  # run CASE STATE script args...: leaves $B/CASE/{rc,out,err,calls,sleeps}
  local d="$B/$1" state=$2 script=$3; shift 3
  mkdir "$d"; : > "$d/calls"; : > "$d/sleeps"
  STUB_DIR="$d" STUB_STATE="$state" PATH="$B/stub:$PATH" \
    "$HERE/bin/$script" "$@" </dev/null >"$d/out" 2>"$d/err"
  echo $? > "$d/rc"
}
at() { D="$B/$1"; RC="$(cat "$D/rc")"; }   # the case the checks below look at

# The cases share nothing, so they run at the same time: starting a process is
# slow on some Macs, and these start a few hundred.
run status-local idle agent-status &
run status-mac idle agent-status -S mac &
run msg-local idle agent-msg --wait block:m hello &
run msg-mac idle agent-msg -S mac --wait block:m hello &
run status-away idle agent-status -S away &
run msg-away idle agent-msg -S away --timeout 4 block:m hello &
run msg-blocked blocked agent-msg -S mac --timeout 4 block:m hello &
run msg-reply idle agent-msg -S mac --wait block:m "two words" $'and\na newline' &
run json idle agent-status -S mac --json &
run json-label idle agent-status -S mac -s beta --json &
run json-id idle agent-status -S mac -s session:b --json &
run table idle agent-status -S mac --all &
wait

no_S()  { [[ -s "$D/calls" ]] && ! grep -q '^-S|' "$D/calls"; }
all_S() { [[ -s "$D/calls" ]] && ! grep -qv '^-S|mac|' "$D/calls"; }
typed() { grep -E '^(-S\|[^|]*\|)?send(-key)?\|' "$D/calls"; }
untyped() { [[ -s "$D/calls" ]] && ! typed >/dev/null; }
why()   { echo "rc=$RC out=$(cat "$D/out") err=$(cat "$D/err") calls=$(tr '\n' ' ' < "$D/calls")"; }

hd "-S reaches every rex call, or none"
at status-local
[[ $RC == 0 ]] && no_S && ok "agent-status without -S" || bad "agent-status without -S: $(why)"
at status-mac
[[ $RC == 0 ]] && all_S && ok "agent-status -S mac" || bad "agent-status -S mac: $(why)"
at msg-local
[[ $RC == 0 ]] && no_S && ok "agent-msg without -S" || bad "agent-msg without -S: $(why)"
at msg-mac
[[ $RC == 0 ]] && all_S && ok "agent-msg -S mac" || bad "agent-msg -S mac: $(why)"

hd "unreachable host"
at status-away
[[ $RC == 1 ]] && grep -q '^agent-status: .*away' "$D/err" && ok "agent-status: exit 1, names the host" || bad "agent-status: $(why)"
[[ ! -s "$D/out" ]] && ok "agent-status: no empty table" || bad "agent-status: $(why)"
at msg-away
[[ $RC == 1 ]] && grep -q '^agent-msg: .*away' "$D/err" && ok "agent-msg: exit 1, names the host" || bad "agent-msg: $(why)"
[[ ! -s "$D/sleeps" ]] && ok "agent-msg: fails without waiting" || bad "agent-msg slept: $(tr '\n' ' ' < "$D/sleeps")"
untyped && ok "agent-msg: nothing typed" || bad "agent-msg typed: $(why)"

hd "agent-msg"
at msg-blocked
[[ $RC == 2 ]] && grep -q "'blocked' after 4s" "$D/err" && ok "blocked pane: exit 2 at the timeout" || bad "blocked: $(why)"
untyped && ok "blocked pane: nothing typed" || bad "blocked, but typed: $(why)"
at msg-reply
want='-S|mac|send|-b|block:m|two words and a newline|
-S|mac|send-key|-b|block:m|enter|'
[[ "$(typed)" == "$want" ]] && ok "types the text as one line, then Enter once" || bad "typed: $(typed)"
[[ $RC == 0 && "$(cat "$D/out")" == $'the question\nthe reply' ]] && ok "--wait prints the captured reply" || bad "reply: $(why)"

hd "agent-status output"
panes() { jq -r '.[] | [.session, .tab, .pane, .block, .app, .state, .kind, .msg] | join("|")' "$D/out"; }
row()   { grep "$1" "$D/out" | tr -s ' ' '|'; }
A1='alpha|build|worker|block:a1|claude-code|working||running tests'
A2='alpha|build||block:a2|codex|done||'
B1='beta|review|reviewer|block:b1|codex|blocked|permission|Allow command?'
at json
[[ "$(panes)" == "$A1"$'\n'"$A2"$'\n'"$B1" ]] && ok "--json: every agent pane, with a missing label left empty" || bad "--json: $(why)"
at json-label
[[ "$(panes)" == "$B1" ]] && ! grep -q 'session:a' "$D/calls" && ok "-s <label>: that session only, the other not queried" || bad "-s <label>: $(why)"
at json-id
[[ "$(panes)" == "$B1" ]] && ok "-s <id>: the same" || bad "-s <id>: $(why)"
at table
[[ "$(row block:b1)" == 'beta|review|reviewer|codex|blocked(permission)|block:b1|Allow|command?' ]] && ok "table: a blocked pane and its question" || bad "table: $(cat "$D/out")"
[[ "$(row block:a3)" == 'alpha|build|shell|-|-|block:a3'* ]] && ok "table: an empty field does not shift the columns" || bad "table: $(cat "$D/out")"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[[ $FAIL -eq 0 ]]
