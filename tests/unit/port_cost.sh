#!/usr/bin/env bash
# port-cost.sh on made-up Claude Code transcripts: the price of each kind of
# token, one count per response, subagents, only the turns with a mark of the
# subject, several subjects in one turn, an unknown model, a deleted
# transcript, DRUPILOT_COST_REPORT=off, what port-report.sh and
# port-summary.sh show, and the shape of config/pricing.json.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
C="$T_REPO/scripts/analysis/port-cost.sh"
mod() { mkdir -p "$T_TMP/$1"; printf 'name: %s\ntype: module\ncore_version_requirement: ^11\n' "$1" > "$T_TMP/$1/$1.info.yml"; }
mod a; mod b
A="$T_TMP/a"; B="$T_TMP/b"
P="$HOME/.claude/projects/-x"; L="$XDG_DATA_HOME/drupilot/usage"
mkdir -p "$P/s1/subagents" "$L"
user() { printf '{"type":"user","timestamp":"2026-01-01T%s.000Z","origin":{"kind":"%s"},"message":{"content":"SECRET text"}}\n' "$1" "${2:-human}"; }
# resp TIME ID MODEL IN OUT CACHE_READ WRITE_5M WRITE_1H [EXTRA USAGE]
resp() {
  printf '{"type":"assistant","timestamp":"2026-01-01T%s.500Z","message":{"id":"%s","model":"%s","usage":{"input_tokens":%s,"output_tokens":%s,"cache_read_input_tokens":%s,"cache_creation_input_tokens":%s,"cache_creation":{"ephemeral_5m_input_tokens":%s,"ephemeral_1h_input_tokens":%s}%s}}}\n' \
    "$1" "$2" "$3" "$4" "$5" "$6" "$(($7 + $8))" "$7" "$8" "${9:-}"
}
mark() { printf '2026-01-01T%sZ\t%s\n' "$1" "$2"; }
cost() { "$T_SH" "$C" --json --subject "$@" 2>/dev/null; }

assert_eq "nothing recorded: unavailable, no cost" "$(cost "$A" | jq -c '[.status, .cost_usd]')" '["unavailable",null]'
assert_match "  and the line says n/a" "$("$T_SH" "$C" --subject "$A")" 'n/a'

{ user 10:00:00
  resp 10:00:01 other claude-opus-5-5 1000000 0 0 0 0          # a turn without a mark
  user 11:00:00
  resp 11:00:01 m1 claude-opus-5-5 1000000 10 0 0 0            # a partial line of m1 ...
  resp 11:00:02 m1 claude-opus-5-5 1000000 100000 1000000 100000 100000   # ... and its last one
  user 11:00:03 task-notification                              # not a new turn
  resp 11:00:04 m2 claude-haiku-5-5 100000 0 1 0 0             # a long prompt
  resp 11:00:05 m3 claude-opus-5-5 0 100000 0 0 0 ',"speed":"fast","server_tool_use":{"web_search_requests":2}'
  user 12:00:00
  resp 12:00:01 m4 claude-opus-5-5 1000000 0 0 0 0             # before a's mark: a
  resp 12:00:10 m5 claude-opus-5-5 2000000 0 0 0 0             # between a's and b's: b
  resp 12:00:30 m6 claude-opus-5-5 0 100000 0 0 0              # after the last mark: b
  printf '{"type":"assistant","timest'                          # a line being written
} > "$P/s1.jsonl"
resp 11:00:06 m7 claude-sonnet-5-5-20260901 1000000 0 0 0 0 > "$P/s1/subagents/agent-1.jsonl"
{ mark 11:00:08 "$A"; mark 12:00:05 "$A"; mark 12:00:20 "$B"; } > "$L/s1.tsv"
# m1: 4 + 2 + 0.2 + 0.5 + 0.8 · m2: 0.05 + ~0 · m3: 4 + 0.02 · m4: 4 · m7: 2
assert_eq "each kind of token at its price, only the subject's requests" "$(cost "$A" | jq -c '[.status, .cost_usd, .requests]')" '["ok",17.57,5]'
assert_eq "a shared turn is split at the marks" "$(cost "$B" | jq -c '[.cost_usd, .requests]')" '[10,2]'
assert_eq "models: most expensive first, dated ids joined" "$(cost "$A" | jq -c '[.models[].model]')" '["claude-opus-5-5","claude-sonnet-5-5","claude-haiku-5-5"]'
assert_match "the line is worded as an estimate" "$("$T_SH" "$C" --subject "$A")" '^Approximate cost: about \$17\.57 at API list prices .*not a bill'
assert_eq "without --record nothing is written" "$(find "$XDG_DATA_HOME" -name port-cost.json)" ""

"$T_SH" "$T_REPO/scripts/analysis/port-report.sh" --subject "$A" --output "$T_TMP/rep" > /dev/null 2>&1
assert_match "port-report.sh has the section" "$(cat "$T_TMP/rep/port-report.md")" 'Approximate cost'
assert_eq "port-summary.json has the cost" "$(jq -c '.cost | [.status, .usd, .prices_as_of != null]' "$T_TMP/rep/port-summary.json")" '["ok",17.57,true]'
assert_eq "no text of the conversation is kept" "$(grep -rl SECRET "$XDG_DATA_HOME" "$T_TMP/rep")" ""
"$T_SH" "$C" --subject "$B" --json --record > /dev/null 2>&1
"$T_SH" "$T_REPO/scripts/analysis/layer-report.sh" --subject "$A" --subject "$B" --json --no-write > "$T_TMP/lr.json" 2>/dev/null
assert_eq "layer-report.sh adds up its modules" "$(jq -c .totals.cost_usd "$T_TMP/lr.json")" '27.57'
rm -f "$XDG_DATA_HOME"/drupilot/state/*_b/port-cost.json   # b's only: the key is the path, whose temp part varies
mv "$P/s1.jsonl" "$T_TMP/gone.jsonl"
assert_eq "a deleted transcript: the recorded totals stay" "$(cost "$A" | jq -c '[.status, .cost_usd]')" '["ok",17.57]'
assert_eq "  and an unrecorded one is unavailable" "$(cost "$B" | jq -c '[.status, .sessions.unreadable]')" '["unavailable",1]'

{ user 09:00:00; resp 09:00:01 n1 claude-new-9 1000 0 0 0 0; } > "$P/s2.jsonl"
mark 09:00:02 "$A" > "$L/s2.tsv"
assert_eq "an unknown model is never priced" "$(cost "$A" | jq -c '[.status, .cost_usd, (.models[] | select(.model == "claude-new-9") | .cost_usd)]')" '["partial",17.57,null]'
assert_match "  and the amount is a lower bound" "$("$T_SH" "$C" --subject "$A")" 'at least \$17\.57'
assert_eq "off: no figure" "$(DRUPILOT_COST_REPORT=off cost "$A" | jq -c '[.status, .cost_usd, .requests]')" '["off",null,0]'
assert_eq "  in port-summary.sh either" "$(DRUPILOT_COST_REPORT=off "$T_SH" "$T_REPO/scripts/analysis/port-summary.sh" --subject "$A" --json 2>/dev/null | jq -c .cost)" 'null'

# usage_mark: only in a Claude Code session, only on an extension, not when off.
# shellcheck source=/dev/null
. "$T_LIB"
usage_mark "$B"
CLAUDE_CODE_SESSION_ID="../x" usage_mark "$B"
DRUPILOT_COST_REPORT=off CLAUDE_CODE_SESSION_ID=s3 usage_mark "$B"
CLAUDE_CODE_SESSION_ID=s3 usage_mark "$T_TMP"
assert_eq "usage_mark logs nothing without a session, a module or when off" "$(find "$L" -name '*.tsv' | sort | sed 's|.*/||' | tr '\n' ' ')" "s1.tsv s2.tsv "
assert_eq "amounts and token counts are worded the same way everywhere" \
  "$(jq -nrc "$(port_cost_jq_defs)"' [0.004, 0.05, 4, 12.346 | cost_usd_text] + [950, 43600, 3449000 | cost_tokens_text] | join(" ")')" \
  'less than a cent $0.05 $4.00 $12.35 950 44k 3.4M'
(cd "$B" && CLAUDE_CODE_SESSION_ID=s3 usage_mark .)
assert_match "usage_mark logs the time and the absolute path" "$(cat "$L/s3.tsv")" "^20[0-9T:-]+Z	$B\$"

assert_eq "pricing.json: every model has every price" "$(jq -c '[.models | to_entries[] | select([.value | .input, .output, .cache_read, .cache_write_5m, .cache_write_1h] | all(type == "number" and . > 0) | not) | .key]' "$T_REPO/config/pricing.json")" '[]'
assert_eq "  with its source and date" "$(jq -r '(.source | startswith("https://platform.claude.com/")) and (.verified_at | test("^20[0-9]{2}-[0-9]{2}-[0-9]{2}$"))' "$T_REPO/config/pricing.json")" 'true'
t_done
