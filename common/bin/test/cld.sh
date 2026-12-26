#!/usr/bin/env bash
# Logic tests for common/bin/cld. Stubs `claude` and `agy-rex`, so no API calls.
#
#   common/bin/test/cld.sh
#
# cld keeps no state: it probes Claude Code for whether a session title exists
# and then resumes or creates. These tests drive that decision by feeding the
# stub each of the probe's possible replies.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
B="$(mktemp -d "${TMPDIR:-/tmp}/cld-test.XXXXXX")"
trap 'rm -rf "$B"' EXIT
PASS=0; FAIL=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; PASS=$((PASS+1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; FAIL=$((FAIL+1)); }
hd()  { printf '\n\033[1m== %s\033[0m\n' "$1"; }

mkdir -p "$B/stub" "$B/bin" "$B/docs"
for n in cld cldcon cldres cldfork clds cldp cldn cldo cldf agys agyp; do ln -s "$HERE/cld" "$B/bin/$n"; done

# The stub answers the probe (any call carrying -p) from $PROBE_REPLY, and
# records the argv of the real launch to $STUB_OUT.
cat > "$B/stub/claude" <<'EOF'
#!/bin/sh
for a in "$@"; do
  if [ "$a" = "-p" ]; then
    printf '%s\n' "$*" > "$PROBE_ARGV"
    cat "$PROBE_REPLY" >&2
    exit 1
  fi
done
printf '%s\n' "$*" > "$STUB_OUT"
EOF
chmod +x "$B/stub/claude"

MSG_UNKNOWN='Error: --resume requires a valid session ID or session title when used with --print. Usage: claude -p --resume <session-id|title>. Provided value "x" is not a UUID and does not match any session title.'
MSG_KNOWN='Error: No deferred tool marker found in the resumed session. Provide a prompt to continue the conversation.'
MSG_WEIRD='Error: something nobody has seen before'

printf 'contents\n' > "$B/docs/01-framework.md"

run() {  # run <probe-reply> <command> [args...]
  local reply="$1"; shift
  printf '%s\n' "$reply" > "$B/reply"
  rm -f "$B/argv" "$B/probe"
  ( cd "$B" && unset REX_BLOCK &&
    PROBE_REPLY="$B/reply" PROBE_ARGV="$B/probe" STUB_OUT="$B/argv" \
    PATH="$B/bin:$B/stub:$PATH" "$@" >"$B/stderr" 2>&1 )
  if [[ -f "$B/argv" ]]; then cat "$B/argv"; else echo "<not launched>"; fi
}

hd "plain modes"
[[ "$(run "$MSG_KNOWN" cld --model opus)" == "--model opus" ]] && ok "cld passes args through" || bad "cld"
[[ "$(run "$MSG_KNOWN" cldcon)" == "--continue" ]] && ok "cldcon" || bad "cldcon"
[[ "$(run "$MSG_KNOWN" cldres)" == "--resume" ]] && ok "cldres" || bad "cldres"
[[ "$(run "$MSG_KNOWN" cldfork)" == "--fork-session --resume" ]] && ok "cldfork" || bad "cldfork"

hd "clds"
r="$(run "$MSG_UNKNOWN" clds no-such-title)"
case "$r" in *--session-id*-n\ no-such-title*) ok "unknown title -> create ($r)" ;; *) bad "create: $r" ;; esac
r="$(run "$MSG_KNOWN" clds real-title)"
[[ "$r" == "--resume real-title" ]] && ok "known title -> resume ($r)" || bad "resume: $r"
r="$(run "$MSG_WEIRD" clds ambiguous)"
[[ "$r" == "--resume ambiguous" ]] && ok "unrecognised probe reply fails safe" || bad "fail-safe: $r"
r="$(run "$MSG_KNOWN" clds --new real-title)"
case "$r" in *--session-id*) ok "--new creates" ;; *) bad "--new: $r" ;; esac
[[ -f "$B/probe" ]] && bad "--new should skip the probe" || ok "--new skips the probe"
r="$(run "$MSG_KNOWN" clds)"
[[ "$r" == "<not launched>" ]] && ok "no name is refused" || bad "launched: $r"

hd "title derivation"
t() {  # t <file name> <expected title>
  printf 'x\n' > "$B/docs/$1"
  local r; r="$(run "$MSG_UNKNOWN" cldp "docs/$1")"
  case "$r" in *"-n $2 "*) ok "$1 -> $2" ;; *) bad "$1 -> want $2, got: $r" ;; esac
}
t 01-sla-analysis.md sla-analysis
t 7_notes.txt notes
t 123.three-digits.md three-digits
t 2026-planning.md 2026-planning
t plain.md plain
t no-extension no-extension

hd "cldp: create, resume, prefix, title"
r="$(run "$MSG_UNKNOWN" cldp docs/01-framework.md)"
[[ "$r" == *"-n framework"* && "$r" == *" @docs/01-framework.md" ]] && ok "creates and @-tags the original path last" || bad "create: $r"
r="$(run "$MSG_KNOWN" cldp docs/01-framework.md)"
[[ "$r" == "--resume framework" ]] && ok "resume does not resend the prompt" || bad "resume: $r"
r="$(run "$MSG_UNKNOWN" cldp -P my-project docs/01-framework.md)"
[[ "$r" == *"-n my-project-framework"* ]] && ok "-P prefixes" || bad "prefix: $r"
r="$(run "$MSG_UNKNOWN" cldp --prefix my-project- docs/01-framework.md)"
[[ "$r" == *"-n my-project-framework"* ]] && ok "--prefix with trailing separator trimmed" || bad "prefix trim: $r"
[[ "$r" == *"--prefix"* ]] && bad "--prefix leaked to claude" || ok "--prefix not forwarded"
r="$(run "$MSG_UNKNOWN" cldp -P 'has spaces' docs/01-framework.md)"
[[ "$r" == "<not launched>" ]] && ok "prefix with whitespace refused" || bad "launched: $r"
r="$(run "$MSG_UNKNOWN" cldp -P my-project -t explicit docs/01-framework.md)"
[[ "$r" == *"-n my-project-explicit"* ]] && ok "prefix applies to --title" || bad "title: $r"
[[ "$(cat "$B/probe")" == *"--resume my-project-explicit"* ]] && ok "probe checks the final title" || bad "probe: $(cat "$B/probe")"

hd "models and pass-through"
[[ "$(run "$MSG_UNKNOWN" cldn docs/01-framework.md)" == *"--model sonnet"* ]] && ok "cldn -> sonnet" || bad "cldn"
[[ "$(run "$MSG_UNKNOWN" cldo docs/01-framework.md)" == *"--model opus"* ]] && ok "cldo -> opus" || bad "cldo"
[[ "$(run "$MSG_UNKNOWN" cldf docs/01-framework.md)" == *"--model fable"* ]] && ok "cldf -> fable" || bad "cldf"
[[ "$(run "$MSG_UNKNOWN" cldp docs/01-framework.md)" == *"--model"* ]] && bad "cldp passed --model" || ok "cldp passes no --model"
r="$(run "$MSG_KNOWN" cldo docs/01-framework.md)"
[[ "$r" == "--resume framework --model opus" ]] && ok "resume carries the model" || bad "resume model: $r"
r="$(run "$MSG_UNKNOWN" cldp docs/01-framework.md --effort high)"
[[ "$r" == *"--effort high @docs/01-framework.md" ]] && ok "extra flags precede the prompt" || bad "pass-through: $r"

hd "refusals"
r="$(run "$MSG_UNKNOWN" cldp docs/nope.md)"
[[ "$r" == "<not launched>" ]] && grep -q 'not a file' "$B/stderr" && ok "missing file refused, with reason" || bad "missing file: $r"
r="$(run "$MSG_UNKNOWN" cldp docs)"
[[ "$r" == "<not launched>" ]] && ok "directory refused" || bad "directory: $r"
r="$(run "$MSG_UNKNOWN" cldp -t)"
[[ "$r" == "<not launched>" ]] && ok "-t without a value refused" || bad "-t: $r"

hd "agys / agyp (Antigravity)"
# agy-rex is stubbed too. The title lives in a titles file that agy-rex writes
# ("title<TAB>conversation id<TAB>directory"), so these tests write it by hand.
cat > "$B/stub/agy-rex" <<'EOF'
#!/bin/sh
printf '%s\n' "title=$AGY_REX_TITLE :: $*" > "$STUB_OUT"
EOF
chmod +x "$B/stub/agy-rex"
mkdir -p "$B/agy/conversations"
HEREDIR="$(cd "$B" && pwd -P)"
ID1=11111111-1111-4111-8111-111111111111
ID2=22222222-2222-4222-8222-222222222222
KICK='-i Read docs/01-framework.md and follow the instructions in it.'
runa() {  # runa <command> [args...]: like run, with agy's data and titles under $B
  rm -f "$B/argv"
  ( cd "$B" && unset REX_BLOCK &&
    AGY_REX_TITLES="$B/titles.tsv" AGY_REX_DATA="$B/agy" STUB_OUT="$B/argv" \
    PATH="$B/bin:$B/stub:$PATH" "$@" >"$B/stderr" 2>&1 )
  if [[ -f "$B/argv" ]]; then cat "$B/argv"; else echo "<not launched>"; fi
}
r="$(runa agys my-name)"
[[ "$r" == "title=my-name :: " ]] && ok "agys: unknown title -> start, title handed to agy-rex" || bad "agys create: $r"
r="$(runa agyp docs/01-framework.md --model m1)"
[[ "$r" == "title=framework :: --model m1 $KICK" ]] && ok "agyp: starts by telling agy to read the file, flags first" || bad "agyp create: $r"
r="$(runa agyp -P my-project docs/01-framework.md)"
[[ "$r" == "title=my-project-framework :: $KICK" ]] && ok "agyp: -P prefixes" || bad "agyp prefix: $r"

printf 'framework\t%s\t%s\n' "$ID1" "$HEREDIR" > "$B/titles.tsv"
r="$(runa agyp docs/01-framework.md --model m1)"
[[ "$r" == "title=framework :: --model m1 $KICK" ]] && ok "a title whose conversation agy no longer has -> start" || bad "stale id: $r"
: > "$B/agy/conversations/$ID1.db"
r="$(runa agyp docs/01-framework.md --model m1)"
[[ "$r" == "title=framework :: resume $ID1 --model m1" ]] && ok "known title -> resume, prompt not resent" || bad "agyp resume: $r"
r="$(runa agys framework)"
[[ "$r" == "title=framework :: resume $ID1" ]] && ok "agys resumes the same title" || bad "agys resume: $r"
r="$(runa agyp -n docs/01-framework.md)"
[[ "$r" == "title=framework :: $KICK" ]] && ok "-n starts a new one" || bad "agyp -n: $r"
: > "$B/agy/conversations/$ID2.db"
printf 'framework\t%s\t%s\n' "$ID2" "$HEREDIR" >> "$B/titles.tsv"
r="$(runa agys framework)"
[[ "$r" == "title=framework :: resume $ID2" ]] && ok "the newest conversation of a title wins" || bad "newest: $r"
printf 'elsewhere\t%s\t%s\n' "$ID1" "/some/other/dir" >> "$B/titles.tsv"
r="$(runa agys elsewhere)"
[[ "$r" == "title=elsewhere :: " ]] && ok "titles resolve per directory" || bad "per-directory: $r"
r="$(runa agyp docs/nope.md)"
[[ "$r" == "<not launched>" ]] && ok "agyp: missing file refused" || bad "agyp missing file: $r"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[[ $FAIL -eq 0 ]]
