#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/analysis/port-cost.sh
# Estimate what porting a module or theme cost in model usage: the tokens of
# the Claude Code requests that worked on it, at Anthropic's API list prices
# (config/pricing.json). It is an ESTIMATE for the developer, not a bill: with a
# Claude subscription nothing is charged per token.
#
# How a request is attributed: the flow's scripts log "this session works on
# this subject now" (usage_mark in scripts/lib/state.sh). Of a session, only the
# turns (from one message of the developer to the next) with such a mark count,
# and in a turn that worked on several subjects each request goes to the subject
# of the next mark, or of the last one. Subagents count too. So unrelated work in
# the same session is left out, and so is a turn that only edited files by hand.
#
# Where the tokens come from: the usage Claude Code records in its own local
# transcripts (${CLAUDE_CONFIG_DIR:-~/.claude}/projects/). Only the time, the
# model and the token counts are read; nothing leaves the machine. Claude Code
# deletes old transcripts, so --record keeps the totals of each session.
#
# Usage:
#   port-cost.sh [--subject DIR] [--json | --line] [--record]
#
# Options:
#   --subject DIR  The module/theme directory (default: current directory).
#   --json         Print the JSON below on STDOUT.
#   --line         Print one sentence for a summary (the default output).
#   --record       Also keep the result in the subject's hidden state dir
#                  (port-cost.json), which port-report.sh and port-summary.sh
#                  read. Without it nothing is written.
#   -h, --help     Show this help.
#
# JSON:
#   {schema: 1, subject,
#    status,       ok | partial (a model without a known price, or a session that
#                  can no longer be read: the cost is a lower bound) |
#                  unavailable (nothing recorded) | off (DRUPILOT_COST_REPORT)
#    cost_usd,     null when nothing could be priced
#    prices: {source, verified_at},
#    tokens: {input, output, cache_read, cache_write, total}, requests,
#    models: [{model, cost_usd (null: no known price), requests, input, output,
#              cache_read, cache_write}],
#    sessions: {counted, unreadable}, from, to,
#    by_session: {SESSION: {requests, from, to, models}}}
# The final answer of the running turn is not in the transcript yet, so a later
# run gives slightly more.
#
# Exit codes: 0 ok (also when unavailable or off) · 1 usage error / not a module
#             or theme / jq missing.
# =============================================================================
set -euo pipefail

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SUBJECT=""; AS_JSON=0; RECORD=0
usage() { print_usage "$0"; }
while [[ $# -gt 0 ]]; do
  case "$1" in
    --subject) SUBJECT="${2:-}"; shift 2 || die "--subject needs a directory" 1;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --json) AS_JSON=1; shift;;
    --line) AS_JSON=0; shift;;
    --record) RECORD=1; shift;;
    -h|--help) usage; exit 0;;
    *) log_err "Unknown argument: $1"; usage >&2; exit 1;;
  esac
done
have_cmd jq || die "jq is required for port-cost.sh (run /drupilot-doctor)." 1
[[ -n "$SUBJECT" ]] || SUBJECT="$PWD"
[[ -d "$SUBJECT" ]] || die "Subject directory not found: $SUBJECT" 1
SUBJECT="$(cd "$SUBJECT" && pwd)"
is_drupal_extension_dir "$SUBJECT" || die "Not a module/theme directory (no *.info.yml): $SUBJECT" 1

PRICES="$(plugin_root)/config/pricing.json"
KEPT="$(port_cost_file "$SUBJECT")"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/drupilot-cost.XXXXXX")" || die "mktemp failed" 1
trap 'rm -rf "$TMP"' EXIT

# One session's requests for the subject, summed per model and priced. Input:
# the transcript lines (-R: a line still being written does not stop it).
# A response spans several lines with the same message id: the one with the most
# output tokens is the final one.
cat > "$TMP/session.jq" <<'JQ'
def sec: .[0:19];
def n: if type == "number" then . else 0 end;
def model_id: sub("^.*anthropic\\."; "") | sub("\\[.*$"; "") | sub("@.*$"; "")
  | sub("-v[0-9]+(:[0-9]+)?$"; "") | sub("-20[0-9]{6}$"; "");
def starts_turn:
  .type == "user" and .isSidechain != true and .isMeta != true and .isCompactSummary != true
  and ((.origin.kind? // "human") == "human")
  and ((.message.content | if type == "array" then any(.[]; .type? == "tool_result") else false end) | not);
def priced($p):
  .u as $u
  | ($p.models[.model] // null) as $m
  | if $m == null then null else
      ($u.input_tokens | n) as $in | ($u.output_tokens | n) as $out
      | ($u.cache_read_input_tokens | n) as $cr | ($u.cache_creation_input_tokens | n) as $cw
      | ($u.cache_creation.ephemeral_1h_input_tokens? | n) as $w1
      | (if $m.long_prompt != null and ($in + $cr + $cw) > $m.long_prompt.over_tokens then $m.long_prompt else $m end) as $r
      | (if $u.speed? == "fast" and $m.fast != null then $m.fast else null end) as $f
      | (if $f == null then 1 else $f.input / $m.input end) as $x
      | (($in * $r.input + $cr * $r.cache_read + $w1 * $r.cache_write_1h + ($cw - $w1) * $r.cache_write_5m) * $x
         + $out * (if $f == null then $r.output else $f.output end)) / 1000000
      | . * (if $u.inference_geo? == "us" then $p.us_inference_multiplier else 1 end)
      | . + ($u.server_tool_use.web_search_requests? | n) * $p.web_search_per_1000 / 1000
    end;
$prices[0] as $p
| ($marks | split("\n") | map(select(length > 0) | split("\t") | {t: (.[0] | sec), s: .[1]}) | sort_by(.t)) as $k
| reduce (inputs | fromjson? | select(type == "object" and (.timestamp | type) == "string")) as $e ({b: [], m: {}};
    if $e | starts_turn then .b += [$e.timestamp | sec]
    elif $e.type == "assistant" and ($e.message.usage? | type) == "object" and ($e.message.id? | type) == "string"
         and $e.message.model != "<synthetic>" then
      (.m[$e.message.id] // null) as $old
      | if $old == null or ($old.u.output_tokens | n) <= ($e.message.usage.output_tokens | n)
        then .m[$e.message.id] = {t: ($old.t // ($e.timestamp | sec)), model: ($e.message.model | tostring | model_id), u: $e.message.usage}
        else . end
    else . end)
| (.b | unique) as $b
| [.m[]] as $msgs
# Each turn with marks: [from, to) and its marks.
| [ range(0; ($b | length)) as $i
    | {from: $b[$i], to: ($b[$i + 1] // "9999")}
    | . as $w
    | .k = [$k[] | select(.t >= $w.from and .t < $w.to)]
    | select(any(.k[]; .s == $subject)) ] as $turns
| [ $turns[] as $w
    | $msgs[] | select(.t >= $w.from and .t < $w.to)
    | . as $m
    | select(((first($w.k[] | select(.t >= $m.t)) // $w.k[-1]).s) == $subject)
    | . + {cost: priced($p)} ] as $mine
| if ($mine | length) == 0 then null else
  {requests: ($mine | length), from: ([$mine[].t] | min), to: ([$mine[].t] | max),
   models: ($mine | group_by(.model) | map({key: .[0].model, value: {
     requests: length,
     cost_usd: (if any(.[]; .cost == null) then null else ([.[].cost] | add) end),
     input: ([.[].u.input_tokens | n] | add), output: ([.[].u.output_tokens | n] | add),
     cache_read: ([.[].u.cache_read_input_tokens | n] | add),
     cache_write: ([.[].u.cache_creation_input_tokens | n] | add)}}) | from_entries)}
  end
JQ

# The sessions that marked the subject, plus the ones a kept record names.
kept='{}'
if [[ -s "$KEPT" ]]; then
  kept="$(jq -c 'if type == "object" then (.by_session // {}) else {} end' "$KEPT" 2>/dev/null || true)"
  [[ -n "$kept" ]] || kept='{}'
fi
printf '%s\n' "$kept" > "$TMP/sessions.json"
UNREADABLE=0
if cost_report_on; then
  for log in "$(usage_log_dir)"/*.tsv; do
    [[ -r "$log" ]] || continue
    awk -F '\t' -v s="$SUBJECT" '$2 == s { f = 1 } END { exit !f }' "$log" || continue
    sid="${log##*/}"; sid="${sid%.tsv}"
    one=""
    for tr in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$sid".jsonl; do
      [[ -r "$tr" ]] || continue
      # (The newline after each file: its last line may still be being written.)
      { cat "$tr"; echo
        if [[ -d "${tr%.jsonl}/subagents" ]]; then
          # shellcheck disable=SC2016  # expanded by the inner sh
          find "${tr%.jsonl}/subagents" -type f -name 'agent-*.jsonl' \
            -exec sh -c 'for f in "$@"; do cat "$f"; echo; done' sh {} + < /dev/null
        fi
      } > "$TMP/lines" 2>/dev/null || true
      one="$(jq -nRc --arg subject "$SUBJECT" --rawfile marks "$log" --slurpfile prices "$PRICES" \
        -f "$TMP/session.jq" "$TMP/lines" 2>/dev/null || true)"
      break
    done
    # Keep the larger of the two counts: a transcript can only be cut, never
    # lose requests that happened.
    if [[ -n "$one" && "$one" != "null" ]]; then
      jq -c --arg sid "$sid" --argjson one "$one" \
        'if ((.[$sid].requests // 0) > $one.requests) then . else .[$sid] = $one end' \
        "$TMP/sessions.json" > "$TMP/next.json" && mv -f "$TMP/next.json" "$TMP/sessions.json"
    elif ! jq -e --arg sid "$sid" 'has($sid)' "$TMP/sessions.json" > /dev/null 2>&1; then
      UNREADABLE=$((UNREADABLE + 1))
    fi
  done
  OFF=false
else
  OFF=true
fi

RESULT="$(jq -c --arg subject "$SUBJECT" --argjson off "$OFF" --argjson unreadable "$UNREADABLE" --slurpfile prices "$PRICES" '
  def r4: if . == null then null else (. * 10000 | round) / 10000 end;
  (if $off then {} else . end) as $s
  | [$s[].models | to_entries[]] as $e
  | ($e | group_by(.key) | map({
      model: .[0].key,
      cost_usd: (if any(.[]; .value.cost_usd == null) then null else ([.[].value.cost_usd] | add | r4) end),
      requests: ([.[].value.requests] | add), input: ([.[].value.input] | add), output: ([.[].value.output] | add),
      cache_read: ([.[].value.cache_read] | add), cache_write: ([.[].value.cache_write] | add)})
     | sort_by(-(.cost_usd // 0), .model)) as $m
  | ([$e[].value.cost_usd | select(. != null)]) as $known
  | {input: ([$m[].input] | add // 0), output: ([$m[].output] | add // 0),
     cache_read: ([$m[].cache_read] | add // 0), cache_write: ([$m[].cache_write] | add // 0)} as $t
  | {schema: 1, subject: $subject,
     status: (if $off then "off" elif ($e | length) == 0 then "unavailable"
              elif $unreadable > 0 or any($m[]; .cost_usd == null) then "partial" else "ok" end),
     cost_usd: (if ($known | length) == 0 then null else ($known | add | r4) end),
     prices: {source: $prices[0].source, verified_at: $prices[0].verified_at},
     tokens: ($t + {total: ($t.input + $t.output + $t.cache_read + $t.cache_write)}),
     requests: ([$m[].requests] | add // 0),
     models: $m,
     sessions: {counted: ($s | length), unreadable: $unreadable},
     from: ([$s[].from] | min), to: ([$s[].to] | max),
     by_session: $s}' "$TMP/sessions.json")"
[[ -n "$RESULT" ]] || die "Could not compute the estimate for $SUBJECT." 1

if [[ "$RECORD" == "1" ]] && printf '%s' "$RESULT" | jq -e '.status == "ok" or .status == "partial"' > /dev/null; then
  d="$(project_state_dir "$SUBJECT")"
  if t="$(mktemp "$d/.port-cost.XXXXXX" 2>/dev/null)"; then
    { printf '%s\n' "$RESULT" | jq -S . > "$t" && mv -f "$t" "$KEPT"; } 2>/dev/null \
      || { rm -f "$t"; log_warn "Could not write $KEPT."; }
  else
    log_warn "Could not write $KEPT."
  fi
fi

if [[ "$AS_JSON" == "1" ]]; then
  printf '%s\n' "$RESULT"
else
  printf '%s' "$RESULT" | jq -r "$(port_cost_jq_defs)"' cost_line'
fi
exit 0
