#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/ai/extract.sh
# Run a stage's deterministic extractors on a module/theme and keep their
# reports as canonical raw files (T-M4-05, AR-07, AR-10, 05-R3, ADR 0022):
#
#   <state>/raw/<NN>-<stage>-<tool>.json
#
# NN is the stage's place in config/pipeline.json. The tools are run-rector.sh
# (a dry-run), run-phpstan.sh, run-phpcs.sh, check-port-safety.sh,
# scan-signature-changes.sh, lint-extension-metadata.sh, php-target.sh (the
# PHP window's removed and deprecated constructs), php-lint-window.sh
# (php -l on each PHP minor of the window, in Docker; its legs skipped
# without a Docker daemon), run-phpcompat.sh (PHPCompatibility over the
# window, report-only: ok, degraded or skipped) and scan-removals.sh (what
# the subject takes from core that a major of the plan removes; the release
# feed answers frozen in the root's lock: ADR 0031), each with --json;
# every report goes through canon_json with the Drupal root (root-relative
# paths, sorted keys; its own timestamps moved under meta: DET-2). Then the
# anchor of every (file, line) the reports name in a PHP file is computed
# once, in the bed, by the staged
# scripts/php/anchor.php (stage_runtime) and kept as <NN>-<stage>-anchors.json
# (without a PHP runner: {"unavailable": true}), so scripts/ai/
# normalize-findings.sh needs no PHP. An index, <NN>-<stage>-index.json, names
# the subject, the target major and each tool's file and exit code. A stage's
# previous raw files (its tool files, whatever NN they were written with) are
# replaced; other stages' are kept. A PHPStan error in a trait ("<file> (in
# context of class X)") is anchored in the trait's file.
#
# Usage:
#   extract.sh --subject DIR [--stage S] [--fresh] [--json] [-h|--help]
#     --subject DIR  the module/theme (inside its Drupal root or test-bed)
#     --stage S      the stage id of config/pipeline.json (default assess)
#     --fresh        run every tool, even when another stage's reports were
#                    made from the same inputs
#     --json         print the index on STDOUT
#
# Reuse: the index keeps inputs_key, the hash of what the reports depend on
# (the subject's digest, drupilot's version, the root's composer.json and
# composer.lock, .drupilot.json, DDEV configuration and lock outside its times,
# the root's and the subject's tool configs, the DRUPILOT_* settings and the
# runner). When another stage's index has the key this stage starts
# from, its reports are copied under this stage's name instead of running
# the tools again (reused_from names it): the php and validate stages of a
# port that changed nothing in between gave byte-identical reports (1.6). In
# deterministic mode only (DRUPILOT_DETERMINISTIC); never when a report was no
# verdict (a crash, no Docker, an unread release feed), nor when another
# extension of the root changed since.
#
# Gate: the tools' own (the `analyze` profile). Exit codes: 0 every report
# written · 1 usage error · 2 no Drupal root or jq missing · 3 Rector or
# PHPStan gave no verdict (a crash, a DET-1 refusal, or no report at all: see
# their raw file); the other reports are still written.
# =============================================================================
set -euo pipefail
# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SUBJECT=""; STAGE="assess"; AS_JSON=0; FRESH=0
usage() { print_usage "${BASH_SOURCE[0]}"; }
while [[ $# -gt 0 ]]; do
  case "$1" in
    --subject) SUBJECT="${2:-}"; shift 2 || die "--subject needs a value" 1;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --stage) STAGE="${2:-}"; shift 2 || die "--stage needs a value" 1;;
    --stage=*) STAGE="${1#*=}"; shift;;
    --json) AS_JSON=1; shift;;
    --fresh) FRESH=1; shift;;
    -h|--help) usage; exit 0;;
    *) die "Unknown argument: $1 (see --help)" 1;;
  esac
done
[[ -n "$SUBJECT" ]] || die "Pass --subject DIR (see --help)." 1
[[ -d "$SUBJECT" ]] || die "Subject '$SUBJECT' is not a directory." 1
have_cmd jq || die "jq is required (run /drupilot-doctor)." 2
SUBJECT="$(cd "$SUBJECT" && pwd)"
NN="$(jq -r --arg s "$STAGE" '[.stages[].id] | index($s) // empty' "$(plugin_root)/config/pipeline.json" 2> /dev/null || true)"
[[ -n "$NN" ]] || die "Unknown stage '$STAGE' (see config/pipeline.json)." 1
NN="$(printf '%02d' "$((NN + 1))")"
ROOT="$(subject_project_root "$SUBJECT")"
[[ -n "$ROOT" && -d "$ROOT" ]] || die "No Drupal root for $SUBJECT (run /drupilot-setup first)." 2
ROOT="$(cd "$ROOT" && pwd)"
case "$SUBJECT" in "$ROOT"/*) SUBJECT_REL="${SUBJECT#"$ROOT"/}";; *) die "Subject '$SUBJECT' is outside its Drupal root '$ROOT'." 2;; esac
MACHINE="$(subject_machine_name "$SUBJECT" 2> /dev/null || basename "$SUBJECT")"
RAW="$(project_state_dir "$SUBJECT")/raw"
mkdir -p "$RAW" || die "Cannot create $RAW." 2
# The stage's previous raw files, whatever NN they were written with (the
# stage may have moved in config/pipeline.json); each tool's name exactly, so
# another stage whose id starts with this one is never touched.
TOOL_FILES="index rector phpstan phpcs port-safety signatures metadata php-target php-lint phpcompat removals anchors"
for t in $TOOL_FILES; do for f in "$RAW"/[0-9][0-9]-"$STAGE"-"$t".json; do [[ -f "$f" ]] && rm -f "$f"; done; done

TMP="$(mktemp -d "${TMPDIR:-/tmp}/drupilot-extract.XXXXXX")"
trap 'rm -rf "$TMP" 2> /dev/null || true' EXIT
S="$(plugin_root)/scripts"
TOOLS_TSV="$TMP/tools.tsv"; : > "$TOOLS_TSV"
# extract TOOL CMD... -> runs the tool (its STDERR relayed), keeps its report
# canonical as <NN>-<stage>-<TOOL>.json and records its exit code.
extract() {
  local tool="$1" rc=0 out="$RAW/$NN-$STAGE-$1.json"; shift
  log_step "extract: $tool"
  ( cd "$ROOT" && "$@" ) > "$TMP/$tool.out" < /dev/null || rc=$?
  if jq -e -s 'length == 1 and (.[0] | type) == "object"' "$TMP/$tool.out" > /dev/null 2>&1; then
    # A report's own timestamps go under meta (DET-2: two runs of the same
    # tree give the same bytes outside it).
    jq '(to_entries | map(select(.key | IN("generated_at", "recorded_at", "at", "timestamp"))) | from_entries) as $t
        | (to_entries | map(select(.key | IN("generated_at", "recorded_at", "at", "timestamp") | not)) | from_entries)
        + (if ($t | length) > 0 then {meta: ((.meta // {}) + $t)} else {} end)' "$TMP/$tool.out" \
      | canon_json "$ROOT" > "$out.tmp" && mv -f "$out.tmp" "$out"
  else
    jq -n --argjson rc "$rc" '{error: "the tool printed no JSON report", exit_code: $rc}' | canon_json > "$out"
  fi
  printf '%s\t%s\t%s\n' "$tool" "$(basename "$out")" "$rc" >> "$TOOLS_TSV"
  return 0
}
# inputs_key -> the hash of what the reports depend on (see the header).
inputs_key() {
  local f
  {
    printf 'subject %s %s\n' "$SUBJECT_REL" "$(subject_digest "$SUBJECT")"
    printf 'drupilot %s %s\n' "$(plugin_version 2> /dev/null || true)" "$(git -C "$(plugin_root)" rev-parse HEAD 2> /dev/null || true)"
    jq -S -c 'del(.updated, .created, .meta)' "$(lock_path "$ROOT")" 2> /dev/null || true
    # The project's own settings, its PHP and add-ons, and what is installed.
    for f in "$ROOT/.drupilot.json" "$ROOT/composer.json" "$ROOT/composer.lock" "$ROOT"/.ddev/config*.yaml "$(config_get DRUPILOT_PHPCS_RULESET "")"; do
      [[ -n "$f" && -f "$f" ]] && printf 'file %s %s\n' "${f#"$ROOT"/}" "$(file_hash "$f")"
    done
    for f in rector.php rector-compat.php phpstan.neon phpstan.neon.dist phpstan-baseline.neon phpcs.xml phpcs.xml.dist .phpcs.xml; do
      [[ -f "$ROOT/$f" ]] && printf 'root %s %s\n' "$f" "$(file_hash "$ROOT/$f")"
      [[ -f "$SUBJECT/$f" ]] && printf 'subject %s %s\n' "$f" "$(file_hash "$SUBJECT/$f")"
    done
    env | grep '^DRUPILOT_' | LC_ALL=C sort || true
    printf 'runner %s\n' "$(drupal_runner "$ROOT" 2> /dev/null || true)"
  } | sha256_hex
  return 0
}
# settled PREFIX -> 0 when every report of that extraction is a real verdict: a
# crash, a run without Docker or an unread release feed may pass on a retry,
# so none of them is ever copied.
settled() {
  jq -e '(has("error") or .status == "error") | not' "$1-rector.json" > /dev/null 2>&1 \
    && jq -e '(has("error") or .drupilot.status == "crashed") | not' "$1-phpstan.json" > /dev/null 2>&1 \
    && jq -e 'all(.tools[]; .exit_code != 3 or (.tool != "rector" and .tool != "phpstan"))' "$1-index.json" > /dev/null 2>&1 \
    && jq -e '.status == "ok" or .status == "pass" or .status == "fail"' "$1-php-lint.json" > /dev/null 2>&1 \
    && jq -e '.status == "ok"' "$1-phpcompat.json" > /dev/null 2>&1 \
    && jq -e 'has("error") or any(.findings[]?; .action == "verify") | not' "$1-removals.json" > /dev/null 2>&1 \
    && jq -e 'type == "array"' "$1-anchors.json" > /dev/null 2>&1
}
# neighbours_newer INDEX -> 0 when another extension of the root changed after
# that extraction (PHPStan reads the classes of the ones the subject uses). A
# deleted file shows in its directory's time.
neighbours_newer() {
  local d hit=""
  for d in "$ROOT"/web "$ROOT"/docroot "$ROOT"; do
    [[ -d "$d/modules" || -d "$d/themes" ]] || continue
    hit="$(find "$d/modules" "$d/themes" "$d/profiles" \( -name node_modules -o -name vendor -o -name .git -o -path "$SUBJECT" \) -prune \
      -o \( -type f -o -type d \) -newer "$1" ! -name '*.patch' -print 2> /dev/null | sed -n '1p' || true)"
    break
  done
  [[ -n "$hit" ]]
}
IKEY_PRE="$(inputs_key)"; SRC=""
# Not deterministic (DRUPILOT_DETERMINISTIC=false): drupal.org's answers are
# not frozen in the lock, so the tools always run.
deterministic_mode || FRESH=1
if [[ "$FRESH" != "1" ]]; then
  for _ix in "$RAW"/[0-9][0-9]-*-index.json; do
    [[ -f "$_ix" ]] || continue
    case "$_ix" in */[0-9][0-9]-"$STAGE"-index.json) continue;; esac
    [[ "$(jq -r '.inputs_key // empty' "$_ix" 2> /dev/null)" == "$IKEY_PRE" ]] || continue
    _p="${_ix%-index.json}"; _ok=1
    for _t in $(jq -r '.tools[].tool' "$_ix" 2> /dev/null); do [[ -f "$_p-$_t.json" ]] || _ok=0; done
    [[ "$_ok" == "1" ]] && settled "$_p" || _ok=0
    if [[ "$_ok" == "1" ]] && neighbours_newer "$_ix"; then _ok=0; fi
    if [[ "$_ok" == "1" ]]; then SRC="$_p"; break; fi
  done
fi
if [[ -n "$SRC" ]]; then
  log_info "extract: the inputs are the ones of $(basename "$SRC"): its reports are reused (--fresh runs the tools again)."
  for _t in $(jq -r '.tools[].tool' "$SRC-index.json"); do cp "$SRC-$_t.json" "$RAW/$NN-$STAGE-$_t.json"; done
  cp "$SRC-anchors.json" "$RAW/$NN-$STAGE-anchors.json"
  jq -r --arg p "$NN-$STAGE" '.tools[] | "\(.tool)\t\($p)-\(.tool).json\t\(.exit_code)"' "$SRC-index.json" > "$TOOLS_TSV"
else
extract rector bash "$S/analysis/run-rector.sh" --subject "$SUBJECT_REL" --json
extract phpstan bash "$S/analysis/run-phpstan.sh" --subject "$SUBJECT_REL" --json
extract phpcs bash "$S/analysis/run-phpcs.sh" --subject "$SUBJECT_REL" --json
# The core range the port declares is the plan's, not the info.yml's before
# the port (the 1.3 site test: an assess judged ~11.5.0 for a '^11.5 || ^12'
# plan), as scan-removals.sh reads it.
RANGE_ARGS=()
_range="$(plan_get_own "$SUBJECT" .range.constraint)"
[[ -n "$_range" && "$_range" != "null" ]] && RANGE_ARGS=(--core-req "$_range")
extract port-safety bash "$S/analysis/check-port-safety.sh" --subject "$SUBJECT_REL" --no-diff --json ${RANGE_ARGS[@]+"${RANGE_ARGS[@]}"}
extract signatures bash "$S/analysis/scan-signature-changes.sh" --subject "$SUBJECT_REL" --json ${RANGE_ARGS[@]+"${RANGE_ARGS[@]}"}
extract metadata bash "$S/analysis/lint-extension-metadata.sh" --subject "$SUBJECT_REL" --json
extract php-target bash "$S/analysis/php-target.sh" --subject "$SUBJECT_REL" --json
extract php-lint bash "$S/analysis/php-lint-window.sh" --subject "$SUBJECT_REL" --json
extract phpcompat bash "$S/analysis/run-phpcompat.sh" --subject "$SUBJECT_REL" --json
extract removals bash "$S/analysis/scan-removals.sh" --subject "$SUBJECT_REL" --root "$ROOT" --json

# The anchors of every (file, line) the reports name in a PHP file.
log_step "extract: anchors"
jq -n -c --arg sp "$SUBJECT_REL" \
  --slurpfile rector "$RAW/$NN-$STAGE-rector.json" --slurpfile stan "$RAW/$NN-$STAGE-phpstan.json" \
  --slurpfile cs "$RAW/$NN-$STAGE-phpcs.json" --slurpfile safety "$RAW/$NN-$STAGE-port-safety.json" \
  --slurpfile sig "$RAW/$NN-$STAGE-signatures.json" --slurpfile meta "$RAW/$NN-$STAGE-metadata.json" \
  --slurpfile phpt "$RAW/$NN-$STAGE-php-target.json" --slurpfile lint "$RAW/$NN-$STAGE-php-lint.json" \
  --slurpfile pc "$RAW/$NN-$STAGE-phpcompat.json" --slurpfile rm "$RAW/$NN-$STAGE-removals.json" '
  def rootrel: if startswith($sp + "/") then . else $sp + "/" + . end;
  def hunk_lines: split("\n") as $l
    | reduce range(0; $l | length) as $i ({out: [], start: null, ctx: 0, found: true};
        ($l[$i]) as $s
        | if ($s | startswith("@@ ")) then .start = ($s | capture("^@@ -(?<a>[0-9]+)").a | tonumber) | .ctx = 0 | .found = false
          elif .found == false and .start != null and ($s | startswith(" ")) then .ctx += 1
          elif .found == false and .start != null and (($s | startswith("-")) or ($s | startswith("+"))) then .out += [.start + .ctx] | .found = true
          else . end)
    | .out;
  [ (($rector[0].file_diffs // [])[] | .file as $f | ((.diff // "") | hunk_lines)[] | {file: ($f | rootrel), line: .}),
    (($stan[0].files // {}) | to_entries[] | (.key | sub(" \\(in context of (class [^ ()]+|anonymous class|[^ /()]*@anonymous/.*)\\)$"; "")) as $f | (.value.messages // [])[] | {file: ($f | rootrel), line}),
    ((($stan[0].drupilot // {}).runtime_deprecations // [])[] | {file: (.file | rootrel), line}),
    (($cs[0].files // {}) | to_entries[] | .key as $f | (.value.messages // [])[] | {file: ($f | rootrel), line}),
    (($safety[0].findings // [])[], ($sig[0].findings // [])[], ($meta[0].findings // [])[], ($phpt[0].findings // [])[],
     ($pc[0].findings // [])[], ($rm[0].findings // [])[],
     ([($lint[0].legs // [])[] | (.messages // [])[]] | .[])
      | {file: (.file | rootrel), line}) ]
  | map(select((.line | type) == "number" and (.file | test("\\.(php|module|inc|install|theme|profile|engine)$"))))
  | unique' > "$TMP/anchor-req.json"
ANCH="$RAW/$NN-$STAGE-anchors.json"
if [[ "$(jq 'length' "$TMP/anchor-req.json")" == "0" ]]; then
  printf '[]\n' > "$ANCH"
else
  RUNNER="$(drupal_runner "$ROOT")"
  RT=""
  if [[ -n "$RUNNER" ]] || have_cmd php; then RT="$(stage_runtime "$ROOT" || true)"; fi
  if [[ -n "$RT" ]] && (cd "$ROOT" && $RUNNER php "$RT/anchor.php" < "$TMP/anchor-req.json") > "$TMP/anchors.out" 2> "$TMP/anchors.err" \
     && jq -e 'type == "array"' "$TMP/anchors.out" > /dev/null 2>&1; then
    jq -c '[.[] | {file, line, anchor}]' "$TMP/anchors.out" | canon_json > "$ANCH"
  else
    log_warn "No PHP to compute anchors (the bed is not running and there is no host PHP): every anchor is {file}."
    printf '{"unavailable": true}\n' | canon_json > "$ANCH"
  fi
fi
fi

# The index.
TARGET="$(plan_get_own "$SUBJECT" .target.major)"
[[ -n "$TARGET" ]] || TARGET="$(plan_get .target.major "$ROOT" 2> /dev/null || true)"
[[ "$TARGET" =~ ^[0-9]+$ ]] || TARGET="$(DRUPILOT_PROJECT_DIR="$ROOT" resolve_target_major)"
# The key after the run: a tool may write the lock once (a rule audit, a
# frozen answer), so a later stage that starts from it finds this one.
IKEY="$IKEY_PRE"; [[ -n "$SRC" ]] || IKEY="$(inputs_key)"
jq -R -s --arg st "$STAGE" --arg mn "$MACHINE" --arg sp "$SUBJECT_REL" --argjson t "$TARGET" \
  --arg sd "$(subject_digest "$SUBJECT")" --argjson da "$(subject_digest_algo)" --arg ik "$IKEY" \
  --arg from "$([[ -z "$SRC" ]] || basename "$SRC-index.json")" '
  {stage: $st, subject: {machine_name: $mn, path: $sp}, target_major: $t, subject_digest: $sd, digest_algo: $da,
   inputs_key: $ik, reused_from: (if $from == "" then null else $from end),
   tools: (split("\n") | map(select(length > 0) | split("\t") | {tool: .[0], file: .[1], exit_code: (.[2] | tonumber)}))}' \
  "$TOOLS_TSV" | canon_json > "$RAW/$NN-$STAGE-index.json"
log_ok "extract: $(grep -c . "$TOOLS_TSV") report(s) and the anchors in $RAW ($NN-$STAGE-*)"
[[ "$AS_JSON" == "1" ]] && cat "$RAW/$NN-$STAGE-index.json"
# Rector or PHPStan gave no verdict (a crash, a DET-1 refusal, no report at
# all): exit 3.
if awk -F'\t' '($1 == "rector" || $1 == "phpstan") && $3 == 3 { f = 1 } END { exit !f }' "$TOOLS_TSV" \
   || jq -e '(has("error") and has("exit_code") and (has("file_diffs") | not)) or .status == "error"' "$RAW/$NN-$STAGE-rector.json" > /dev/null 2>&1 \
   || jq -e '(has("error") and has("exit_code") and (has("files") | not)) or .drupilot.status == "crashed"' "$RAW/$NN-$STAGE-phpstan.json" > /dev/null 2>&1; then
  log_warn "extract: Rector or PHPStan gave no verdict (see its raw file)."
  exit 3
fi
exit 0
