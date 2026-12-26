#!/usr/bin/env bash
# Tests for common/rex/bin/agy-rex. Stubs `agy`, so no account and no API calls.
#
#   common/rex/test/agy-rex.sh
#
# The pass-through cases run without a terminal. The session cases need one
# (agy-rex reports to /dev/tty), so they run under script(1), with a stub agy
# that holds a conversation lock open the way the real one does. Those are
# skipped where script(1) has no -c (macOS).
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
B="$(mktemp -d "${TMPDIR:-/tmp}/agy-rex-test.XXXXXX")"
trap 'rm -rf "$B"' EXIT
PASS=0; FAIL=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; PASS=$((PASS+1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; FAIL=$((FAIL+1)); }
hd()  { printf '\n\033[1m== %s\033[0m\n' "$1"; }

mkdir -p "$B/stub" "$B/data/conversations" "$B/data/presence" "$B/data/cache" "$B/work"
ID1=11111111-1111-4111-8111-111111111111
ID2=22222222-2222-4222-8222-222222222222
GONE=99999999-9999-4999-8999-999999999999
: > "$B/data/conversations/$ID1.db"
: > "$B/data/conversations/$ID2.db"

# Stub agy: records its argv. With STUB_HOLD it also behaves like a session:
# opens presence/<id>.lock after a moment (a new conversation has no id before
# the first prompt), optionally moves to a second one, then exits.
cat > "$B/stub/agy" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" > "$STUB_OUT"
printf '%s\n' "token=${OSC7577_TOKEN:-unset} title=${AGY_REX_TITLE:-unset}" > "$STUB_ENV"
[ -n "${STUB_HOLD:-}" ] || exit 0
sleep 1
exec 9>"$AGY_REX_DATA/presence/$STUB_HOLD.lock"
sleep 4
if [ -n "${STUB_THEN:-}" ]; then
  exec 9>&-
  exec 9>"$AGY_REX_DATA/presence/$STUB_THEN.lock"
  sleep 4
fi
exit 7
EOF
chmod +x "$B/stub/agy"

run() {  # run [VAR=value...] -- agy-rex args: no terminal, so always a pass-through
  local envs=()
  while [[ "$1" != -- ]]; do envs+=("$1"); shift; done; shift
  rm -f "$B/argv"
  ( cd "$B/work" && env -u OSC7577_TOKEN -u AGY_REX_TITLE \
      AGY_REX_DATA="$B/data" AGY_REX_TITLES="$B/titles.tsv" STUB_OUT="$B/argv" STUB_ENV="$B/env" \
      PATH="$B/stub:$PATH" ${envs[@]+"${envs[@]}"} "$HERE/bin/agy-rex" "$@" </dev/null >"$B/out" 2>"$B/stderr" )
  echo $? > "$B/rc"   # run is called in $(...), so the code goes through a file
  if [[ -f "$B/argv" ]]; then cat "$B/argv"; else echo "<not launched>"; fi
}

hd "pass-through (no terminal)"
[[ "$(run -- models)" == "models" ]] && ok "a subcommand goes straight to agy" || bad "subcommand"
[[ "$(run -- -p 'say hi' --output-format json)" == "-p say hi --output-format json" ]] && ok "print mode goes straight to agy" || bad "print mode"
[[ "$(run OSC7577_TOKEN=tok -- --model m1)" == "--model m1" ]] && ok "in Rex but not on a terminal: still a pass-through" || bad "no tty"

hd "resume <uuid>"
[[ "$(run -- resume "$ID1" --model m1)" == "--conversation $ID1 --model m1" ]] && ok "resume becomes --conversation, flags kept" || bad "resume"
r="$(run -- resume "$GONE" --model m1)"
[[ "$r" == "--model m1" ]] && grep -q 'no saved conversation' "$B/stderr" && ok "a conversation agy no longer has starts fresh, with a warning" || bad "stale resume: $r"
r="$(run -- resume not-a-uuid)"
[[ "$r" == "<not launched>" && "$(cat "$B/rc")" == 64 ]] && ok "resume without a uuid is refused" || bad "bad resume: $r rc=$(cat "$B/rc")"
r="$(run -- --conversation "$GONE")"
[[ "$r" == "<not launched>" && "$(cat "$B/rc")" == 1 ]] && ok "--conversation with an unknown id is refused (agy would hang)" || bad "unknown --conversation: $r rc=$(cat "$B/rc")"
[[ "$(run -- --conversation="$ID1")" == "--conversation=$ID1" ]] && ok "--conversation=<known id> passes as typed" || bad "--conversation="

if ! script -qc true /dev/null >/dev/null 2>&1; then
  hd "sessions: skipped (script(1) has no -c here)"
  printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"; [[ $FAIL -eq 0 ]]; exit
fi

# session [VAR=value...] -- agy-rex args: on a pty, as in a Rex pane. What the
# wrapper writes to /dev/tty (the OSC reports) lands in $B/tty.
session() {
  local envs=()
  while [[ "$1" != -- ]]; do envs+=("$1"); shift; done; shift
  rm -f "$B/argv" "$B/tty" "$B/titles.tsv"
  local cmd; cmd="$(printf '%q ' "$HERE/bin/agy-rex" "$@")"
  ( cd "$B/work" && env -u AGY_REX_TITLE OSC7577_TOKEN=test-token-0123456789abcdef \
      AGY_REX_DATA="$B/data" AGY_REX_TITLES="$B/titles.tsv" STUB_OUT="$B/argv" STUB_ENV="$B/env" \
      PATH="$B/stub:$PATH" ${envs[@]+"${envs[@]}"} script -qec "$cmd" /dev/null >"$B/tty" 2>&1 )
  RC=$?
}
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }
reports() { grep -ao $'\033]7577;[^\033]*' "$B/tty" | sed $'s/^\033]7577;//'; }
mac_ok() {  # the MAC is SHA-256 of "<body>:<token>"
  local body="${1%:mac=*}" mac="${1##*:mac=}"
  [[ "$(printf '%s:%s' "$body" test-token-0123456789abcdef | sha256sum | cut -c1-64)" == "$mac" ]]
}
WORK="$(cd "$B/work" && pwd -P)"

hd "new session: registered once agy has a conversation"
session STUB_HOLD="$ID1" AGY_REX_TITLE=my-title -- --model m1 --effort low --dangerously-skip-permissions -i 'the opening prompt'
[[ "$(cat "$B/argv")" == "--model m1 --effort low --dangerously-skip-permissions -i the opening prompt" ]] && ok "agy gets its arguments unchanged" || bad "argv: $(cat "$B/argv")"
[[ "$(cat "$B/env")" == "token=unset title=unset" ]] && ok "agy sees neither the token nor the title" || bad "env: $(cat "$B/env")"
n="$(reports | wc -l | tr -d ' ')"; r="$(reports | head -1)"
want="argv=$(b64 agy-rex),$(b64 resume),$(b64 "$ID1"),$(b64 --model),$(b64 m1),$(b64 --effort),$(b64 low),$(b64 --dangerously-skip-permissions):cwd=$(b64 "$WORK"):mac="
[[ "$n" == 1 && "$r" == pid=*:time=*:"$want"* ]] && ok "one report: agy-rex resume <id> with the kept flags, no prompt" || bad "report ($n): $r"
mac_ok "$r" && ok "the report's MAC verifies" || bad "mac: $r"
[[ "$(cat "$B/titles.tsv" 2>/dev/null)" == "my-title"$'\t'"$ID1"$'\t'"$WORK" ]] && ok "the title is recorded against the conversation" || bad "titles: $(cat "$B/titles.tsv" 2>/dev/null)"
grep -aq $'\033]7501;state=clear' "$B/tty" && ok "the stale status is cleared when agy exits" || bad "no status clear"
[[ "$RC" == 7 ]] && ok "agy's exit code is passed on" || bad "rc=$RC"

hd "resumed session: registered at launch"
session STUB_HOLD="$ID1" -- resume "$ID1" --model m1
[[ "$(cat "$B/argv")" == "--conversation $ID1 --model m1" ]] && ok "agy opens the conversation" || bad "argv: $(cat "$B/argv")"
n="$(reports | wc -l | tr -d ' ')"
[[ "$n" == 1 && "$(reports)" == *"$(b64 resume),$(b64 "$ID1"),$(b64 --model),$(b64 m1):cwd="* ]] && ok "one report, and no second one for the same conversation" || bad "reports ($n): $(reports)"
[[ ! -e "$B/titles.tsv" ]] && ok "no title, nothing recorded" || bad "titles written without a title"

hd "the pane moves to another conversation (/clear, /resume, /fork)"
session STUB_HOLD="$ID1" STUB_THEN="$ID2" AGY_REX_TITLE=my-title -- --mode accept-edits
n="$(reports | wc -l | tr -d ' ')"
[[ "$n" == 2 && "$(reports | tail -1)" == *"$(b64 resume),$(b64 "$ID2"),$(b64 --mode),$(b64 accept-edits):cwd="* ]] && ok "the report follows to the new conversation" || bad "reports ($n): $(reports | tail -1)"
[[ "$(tail -1 "$B/titles.tsv" | cut -f2)" == "$ID2" && "$(wc -l < "$B/titles.tsv" | tr -d ' ')" == 2 ]] && ok "and so does the title" || bad "titles: $(cat "$B/titles.tsv")"

hd "outside Rex, with a title (agys / agyp in a plain terminal)"
session OSC7577_TOKEN= STUB_HOLD="$ID1" AGY_REX_TITLE=my-title -- --model m1
[[ -z "$(reports)" ]] && ! grep -aq $'\033]7501' "$B/tty" && ok "nothing is written to the terminal" || bad "escape sequences written outside Rex"
[[ "$(cut -f1,2 "$B/titles.tsv" 2>/dev/null)" == "my-title"$'\t'"$ID1" ]] && ok "the title is still recorded" || bad "titles: $(cat "$B/titles.tsv" 2>/dev/null)"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[[ $FAIL -eq 0 ]]
