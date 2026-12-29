#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/analysis/port-report.sh
# Render a human-friendly "port report card" (port-report.md) summarizing what a
# port did and why — the at-a-glance trust artifact for the developer (and a
# maintainer reviewing the change). It reads:
#   * a port MANIFEST JSON (written by the port/refactor flow with the decisions
#     it made), and/or
#   * the cached per-project state: assess.json (verdict/effort) and
#     last-test.json (the preservation verdict).
# Every field is optional and defaults to a clear "n/a" — the report renders even
# from partial data, and never invents a value.
#
# The manifest is plain data the flow records; a minimal shape:
#   {
#     "machine_name": "foo", "type": "module", "phase": "port",
#     "core_version_requirement": "^10 || ^11", "require_php": ">=8.1",
#     "php_target": "8.3", "version_bump": "minor",
#     "rector_official_files": 12,
#     "digests": {"applied": ["Rule\\A"], "rejected": [{"rule":"Rule\\B","reason":"targets 11.2 API"}], "skipped": false},
#     "manual_edits": ["info.yml core_version_requirement",
#                      {"edit": "Twig spaceless", "why": "removed in Twig 3", "change_record": "https://..."}],
#     "deprecations_remaining": 0,
#     "deferred_to_phase2": ["CKEditor 5 plugin rewrite"],
#     "patch": "foo-port-to-drupal-11.patch",
#     "d10_support": "declared-not-verified",
#     "port_safety": <the JSON of check-port-safety.sh --json>,
#     "signature_changes": <the JSON of scan-signature-changes.sh --json>,
#     "origin_hygiene": <the JSON of origin-hygiene.sh --check --json>,
#     "soft_deprecations": <the JSON of classify-deprecations.sh --json>,
#     "metadata_lint": <the JSON of lint-extension-metadata.sh --json>,
#     "verification": {
#       "core_matrix": <the JSON of verify-core-matrix.sh --json>,
#       "phpcs_ruleset": <the .drupilot object of run-phpcs.sh --json>,
#       "commit_hooks": <the JSON of git-hooks.sh --run-equivalents, or
#                        {"bypassed": false, "note": "hooks ran on commit"}>,
#       "negative_controls": [<records of negative-control.sh --json>]
#     },
#     "rector_rules": <run-rector.sh --json .rule_hits: {"official": {"Rule": 3}}>,
#     "rector_reversions": [{"rule": "FunctionFirstClassCallableRector",
#                            "file": "src/Form/F.php", "why": "FAPI callback"}],
#     "post_port_fixes": [{"fix": "...", "file": "...", "why": "...",
#                          "detected_by": "phpunit"}],
#     "preexisting_bugs": [{"issue": "...", "file": "...", "note": "..."}],
#     "behavior_changes": [{"change": "...", "why": "...", "review_hint": "..."}],
#     "tooling_deviations": [{"what": "...", "why": "..."}],
#     "validation": ["how the result was validated", ...],
#     "learned_patterns": {"scan": <the JSON of patterns.sh scan --json, run
#                          before the port>, "recorded": ["pattern-id", ...]}
#   }
# manual_edits items may be a plain string OR an object {edit, why?, change_record?}.
# port_safety and signature_changes are optional; when present the report lists
# their findings.
# soft_deprecations is optional; when present the report renders a "Soft
# deprecations (policy: X)" table (symbol, deprecated in, removed in, effort,
# action) and lists any hard/unknown deprecation still left.
# verification is optional; each key falls back to the per-subject state file
# the script records (core-matrix.json from verify-core-matrix.sh,
# phpcs-ruleset.json from run-phpcs.sh, hooks-substitution.json from
# git-hooks.sh --run-equivalents, negative-controls.json from
# negative-control.sh) and renders "n/a" when neither exists. A
# core-matrix.json computed on different sources than the current subject is
# reported as stale and never used for the Drupal 10 verdict.
# Negative controls: every new test drupilot writes must carry one (red with
# the guarded change undone, green restored); an `ineffective` control is
# flagged, and a control run on sources that changed since is marked stale.
# Pre-existing failures: when last-test.json carries a baseline comparison
# (run-phpunit.sh --baseline before the port), the preservation section lists
# regressions, failures the baseline never meaningfully ran (not baselined:
# a crashed group, or the un-ported module refused by the core), failures that
# pre-exist the port (flagging those that now fail with a different message)
# and tests the port fixed.
# d10_support: declared-not-verified | verified-static (PHPStan + php -l clean on
# a Drupal 10 core including the declared floor minor, runtime not tested) |
# verified-static-above-floor (clean, but only on cores newer than the declared
# floor, e.g. the newest 10.x for ^10) | failed | n/a. A manifest
# "declared-not-verified" is upgraded to the matrix's verdict when a fresh
# core-matrix result exists.
# The structured outcome fields (rector_rules ... validation) are optional and
# merged with the subject's decision log (log-decision.sh, decisions.jsonl)
# by common.sh port_record_json — shapes and kind mapping documented there.
# rector_rules falls back to the rector-rules.json run-rector.sh --apply keeps.
# Each renders a section ("Rector rules and reversions", "Post-port fixes",
# "Behavior changes to review in the PR", "Pre-existing bugs (not fixed by the
# port)", "Tooling and flow deviations", "How it was validated", "Decision
# log") only when it has content, so an older manifest renders as before.
# metadata_lint is optional; it falls back to the state file metadata-lint.json
# (lint-extension-metadata.sh) and renders a "Pre-existing hygiene (not fixed
# in Phase 1)" table, marked stale when the subject changed since the lint.
# learned_patterns is optional; when present the report renders a "Learned
# patterns" section: the catalog hits found before the port (patterns.sh scan:
# pitfalls earlier ports of the project hit) and the ids recorded at its end.
# "Approximate cost" comes from port-cost.sh (the model usage of the port at API
# list prices), recorded here too; there is no section when nothing was recorded.
# origin_hygiene is optional; without it the report runs origin-hygiene.sh
# --check itself, and renders an "Origin hygiene" section only when a baseline
# was recorded (place-subject.sh takes it before placing).
#
# Didactic "changes explained": when a --changes-log file (captured Rector +
# PHPStan deprecation output) is available, the report adds a section that runs it
# through explain-deprecations.sh and groups each recognized D9/10 -> 11 change by
# migration area (Entity API, Twig 3, CKEditor 5, ...) with what changed, the fix
# and a drupal.org change-record link — turning the report into a teaching aid.
#
# Stage: with a --manifest whose phase is "port" (the default) or "refactor",
# the report also records that stage (ported / refactored) in the subject's
# state.json via phase_record (common.sh), which next-step.sh reads.
#
# Usage:
#   port-report.sh --subject DIR [--manifest FILE] [--output DIR] [--changes-log FILE]
#
# --manifest defaults to the module's port-manifest.json in its state dir
# (manifest.sh), when there is one; only a --manifest given records the stage.
#
# Output: writes <output>/port-report.md (default: the visible .drupilot/ artifacts
#         dir at the Drupal root) and prints its path on STDOUT. Logging on STDERR.
#         It also refreshes <output>/port-summary.json (port-summary.sh: the
#         versioned machine summary wrappers read instead of the Markdown).
# Exit codes: 0 ok · 1 usage/error.
# =============================================================================
set -euo pipefail

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SUBJECT=""
MANIFEST=""
OUTPUT=""
CHANGES_LOG=""
usage() { print_usage "$0"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --subject) SUBJECT="${2:-}"; shift 2;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --manifest) MANIFEST="${2:-}"; shift 2;;
    --manifest=*) MANIFEST="${1#*=}"; shift;;
    --output) OUTPUT="${2:-}"; shift 2;;
    --output=*) OUTPUT="${1#*=}"; shift;;
    --changes-log) CHANGES_LOG="${2:-}"; shift 2;;
    --changes-log=*) CHANGES_LOG="${1#*=}"; shift;;
    -h|--help) usage; exit 0;;
    *) log_warn "Unknown argument: $1"; shift;;
  esac
done

have_cmd jq || die "jq is required to render the port report." 1
[[ -n "$SUBJECT" ]] || SUBJECT="$PWD"
[[ -d "$SUBJECT" ]] || die "Subject directory not found: $SUBJECT" 1
SUBJECT="$(cd "$SUBJECT" && pwd)"
usage_mark "$SUBJECT"   # port-cost.sh
# The target major, and the one before it (what d10_support is about: Drupal
# 10 for a port to 11).
TMAJ="$(subject_target_major "$SUBJECT")"
PMAJ=$((TMAJ - 1))

NAME="$(subject_machine_name "$SUBJECT" 2>/dev/null || basename "$SUBJECT")"
STATE_DIR="$(project_state_dir "$SUBJECT")"
# Default the output to the single visible, gitignored .drupilot/ artifacts dir
# at the Drupal root, so the report is easy to find and can never leak into a patch.
[[ -n "$OUTPUT" ]] || OUTPUT="$(project_artifacts_dir "$SUBJECT")"
mkdir -p "$OUTPUT"
OUT_ABS="$(cd "$OUTPUT" && pwd)"
REPORT="$OUT_ABS/port-report.md"

# Default the didactic changes-log to the conventional state-dir path (written by
# the flow when it tees Rector + PHPStan output); silently skip if absent.
[[ -n "$CHANGES_LOG" ]] || { [[ -r "$STATE_DIR/change-log.txt" ]] && CHANGES_LOG="$STATE_DIR/change-log.txt"; }

# Without --manifest, the subject's own port-manifest.json (manifest.sh writes
# it to the state dir) when there is one: a report rendered from the cached
# state alone says require.php "none" and the version bump "n/a" (lab L-PC).
# Only an explicit --manifest records the stage (below).
MANIFEST_GIVEN=0; [[ -n "$MANIFEST" ]] && MANIFEST_GIVEN=1
if [[ -z "$MANIFEST" && -r "$STATE_DIR/port-manifest.json" ]]; then
  MANIFEST="$STATE_DIR/port-manifest.json"
  log_info "No --manifest given: rendering with the module's $MANIFEST."
fi

# Load the manifest (or an empty object) and the cached state.
M='{}'
if [[ -n "$MANIFEST" && -r "$MANIFEST" ]]; then
  M="$(jq -c . "$MANIFEST" 2>/dev/null || echo '{}')"
fi
ASSESS='{}'; [[ -r "$STATE_DIR/assess.json" ]] && ASSESS="$(jq -c . "$STATE_DIR/assess.json" 2>/dev/null || echo '{}')"
TEST='{}';   [[ -r "$STATE_DIR/last-test.json" ]] && TEST="$(jq -c . "$STATE_DIR/last-test.json" 2>/dev/null || echo '{}')"

# mget <jq-filter> <default> — read a scalar from the manifest with a fallback.
mget() { local v; v="$(printf '%s' "$M" | jq -r "$1 // empty" 2>/dev/null)"; [[ -n "$v" ]] && printf '%s' "$v" || printf '%s' "$2"; }
# mlist <jq-filter> — newline list of strings (may be empty).
mlist() { printf '%s' "$M" | jq -r "$1 // [] | .[]? | tostring" 2>/dev/null || true; }

TYPE="$(mget '.type' 'module')"
PHASE="$(mget '.phase' 'port')"
CORE="$(mget '.core_version_requirement' "$(printf '%s' "$ASSESS" | jq -r '.recommended_core_version_requirement // empty' 2>/dev/null)")"
[[ -n "$CORE" ]] || CORE="n/a"
REQ_PHP="$(mget '.require_php' 'none')"
PHP_TARGET="$(mget '.php_target' "$(resolve_php_target "$SUBJECT")")"
BUMP="$(mget '.version_bump' 'n/a')"
RECTOR_FILES="$(mget '.rector_official_files' 'n/a')"
DEPR="$(mget '.deprecations_remaining' 'n/a')"
SOFT_DEPR="$(mget '.soft_deprecations | objects | .counts.soft' '')"
FILES_CHANGED="$(mget '.files_changed | if type == "array" then length else . end' '')"
REVERTS="$(mget '.decisions | objects | .by_kind["rector-revert"]' '0')"
D10="$(mget '.d10_support' '')"
PATCH="$(mget '.patch' '')"

# Preservation: prefer the manifest, fall back to last-test.json.
PRESERVATION="$(mget '.preservation' "$(printf '%s' "$TEST" | jq -r '.preservation // empty' 2>/dev/null)")"
[[ -n "$PRESERVATION" ]] || PRESERVATION="unknown"
# Context from last-test.json for an honest wording (absent in older records).
TEST_TYPE="$(printf '%s' "$TEST" | jq -r '.type // empty' 2>/dev/null || true)"
TEST_BLOCKED="$(printf '%s' "$TEST" | jq -r '.blocked_reason // .js_skipped_reason // empty' 2>/dev/null || true)"
TEST_HAS_TESTS="$(printf '%s' "$TEST" | jq -r 'if has("subject_has_tests") then (.subject_has_tests | tostring) else empty end' 2>/dev/null || true)"
case "$PRESERVATION" in
  verified)              PRES_LINE="✅ **verified** — the adapted test suite is green; behavior is preserved.";;
  verified-partial)      PRES_LINE="🟡 **partially verified** — the groups that ran are green, but some were skipped (an external blocker), so part of the behavior is unproven.";;
  regression)            PRES_LINE="❌ **regression** — a behavioral test is red. Fix the production code (never the test).";;
  not-verified-unbaselined) PRES_LINE="⚠️ **not verified (not baselined)** — no test that passed before the port fails now, but some failing tests were never meaningfully run by the pre-port baseline (their group crashed, or the un-ported module could not be installed on this core), so they may be regressions (listed below). Not green; never counted as pre-existing.";;
  pre-existing-failures) PRES_LINE="🟠 **pre-existing failures** — no test that passed before the port fails now, but tests that already failed in the pre-port baseline still fail (listed below). They are not proof of preservation either way: documented, never hidden.";;
  not-verified-blocked)
    PRES_LINE="⚠️ **not verified (blocked)** — tests exist but could not run"
    if [[ -n "$TEST_BLOCKED" ]]; then PRES_LINE="$PRES_LINE: ${TEST_BLOCKED%.}."
    else PRES_LINE="$PRES_LINE (e.g. Selenium unreachable, PHPUnit/drupal-core-dev not installed)."; fi
    PRES_LINE="$PRES_LINE Documented, not hidden.";;
  not-verified-no-tests)
    # Only claim "ships no tests" when the test run confirmed it: a narrower
    # --type can find no tests in its scope while other groups have them.
    case "$TEST_HAS_TESTS" in
      false) PRES_LINE="⚠️ **not verified** — the subject ships no tests, so preservation cannot be proven. drupilot does not fabricate tests.";;
      true)  PRES_LINE="⚠️ **not verified** — no test ran in the selected scope (\`--type ${TEST_TYPE:-?}\`), although the subject has tests in other groups. Run the whole suite (\`run-phpunit.sh --type all\` / \`/drupilot-test\`) to verify preservation.";;
      *)     PRES_LINE="⚠️ **not verified** — no test ran in the selected scope${TEST_TYPE:+ (\`--type $TEST_TYPE\`)}, so preservation cannot be proven. drupilot does not fabricate tests.";;
    esac;;
  *)                     PRES_LINE="• preservation: not run yet (run /drupilot-test).";;
esac
# A verdict recorded on other sources (or by drupilot 0.9, whose digests are
# of another algorithm) is not current proof: say so next to it.
TEST_STALE=""
if [[ -r "$STATE_DIR/last-test.json" && "$PRESERVATION" != "unknown" ]]; then
  case "$(digest_freshness "$SUBJECT" "$STATE_DIR/last-test.json")" in
    "false sources-changed") TEST_STALE="the sources changed since the last test run";;
    "false digest-algorithm") TEST_STALE="the last test run was recorded by an older drupilot, which cannot tell whether the sources changed since";;
  esac
fi
if [[ -n "$TEST_STALE" ]]; then
  PRES_LINE="$PRES_LINE _(stale: ${TEST_STALE}; re-run /drupilot-test.)_"
fi
# The install smoke (install-smoke.sh, for a subject with no test): install
# evidence next to the verdict, never a verdict of its own.
if [[ -r "$STATE_DIR/install-smoke.json" ]]; then
  _sm="$(jq -r '"\(.status // "")\t\(.core // "?")\t\(.deprecations // "")\t\((.excerpt // "") | split("\n") | map(select(test("Exception|Error|failed|Failed"))) | .[0] // "")"' "$STATE_DIR/install-smoke.json" 2>/dev/null || true)"
  IFS=$'\t' read -r _sms _smc _smd _sme <<< "$_sm" || true
  case "$_sms" in
    passed) PRES_LINE="$PRES_LINE Install smoke (drupilot's own check, not a test of the subject): **passed** on core ${_smc}: it installs, serves the front page and admin/config, and uninstalls${_smd:+ (${_smd} runtime deprecation(s) triggered)}.";;
    failed) PRES_LINE="$PRES_LINE Install smoke (drupilot's own check): **failed** on core ${_smc}${_sme:+: ${_sme}}.";;
  esac
  if [[ "$_sms" == "passed" || "$_sms" == "failed" ]] \
     && [[ "$(digest_freshness "$SUBJECT" "$STATE_DIR/install-smoke.json")" == "false"* ]]; then
    PRES_LINE="$PRES_LINE _(stale: the sources changed since; re-run install-smoke.sh.)_"
  fi
fi
# The test legs (last-test.json legs, T-M5-11): each leg's own verdict under
# the aggregate, when the record holds more than the CURRENT one.
TEST_LEGS="$(printf '%s' "$TEST" | jq -r '(.legs // {}) | if (type == "object" and (keys | length) > 1)
  then (to_entries | map("- \(.key)\(if .value.php != null then " (PHP \(.value.php))" else "" end): \(.value.preservation)"
         + (if (.value.stale // false) then " (stale: recorded on other sources)" else "" end)
         + (if ((.value.tests_failed // []) | length) > 0 then " — failing: \(.value.tests_failed | join(", "))" else "" end)
         + (if (.value.baseline | type) == "object"
            then ([(if (.value.baseline.regressions | length) > 0 then "regressions: \(.value.baseline.regressions | join(", "))" else empty end),
                   (if (.value.baseline.not_baselined | length) > 0 then "not baselined: \(.value.baseline.not_baselined | join(", "))" else empty end),
                   (if (.value.baseline.pre_existing | length) > 0 then "pre-existing: \(.value.baseline.pre_existing | join(", "))" else empty end)]
                  | if length > 0 then " (" + join("; ") + ")" else "" end)
            else "" end)) | join("\n"))
  else empty end' 2>/dev/null || true)"
if [[ -n "$TEST_LEGS" ]]; then
  PRES_LINE="$PRES_LINE

**Test legs** (the verdict above is their aggregate):

$TEST_LEGS"
fi
# Lenient dependencies the run used (last-test.json lenient[], AR-28): named
# next to the verdict, never folded into it.
TEST_LENIENT="$(printf '%s' "$TEST" | jq -r '(.lenient // []) | if type == "array" then join(", ") else empty end' 2>/dev/null || true)"
if [[ -n "$TEST_LENIENT" ]]; then
  _ten=""
  case "$(printf '%s' "$TEST" | jq -r '.preservation // empty' 2> /dev/null || true)" in
    not-verified-no-tests|not-verified-blocked) _ten="No test ran with them: nothing shows that they support this core.";;
  esac
  PRES_LINE="$PRES_LINE

⚠️ **Lenient dependencies:** $TEST_LENIENT installed through composer-drupal-lenient (their \`drupal/core\` constraint ignored). ${_ten:-The verdict does not show that they support this core.}"
fi

VERDICT="$(printf '%s' "$ASSESS" | jq -r '.verdict // .effort // empty' 2>/dev/null || true)"

# Render lists as markdown bullets (or an em dash when empty).
bullets() { local any=0; while IFS= read -r line; do [[ -z "$line" ]] && continue; printf -- '- %s\n' "$line"; any=1; done; [[ "$any" == "0" ]] && printf '_none_\n'; return 0; }

# Didactic "changes explained": run the captured Rector/PHPStan log through the
# deprecation explainer (best-effort; renders nothing when the log is absent or
# matches no known symbol). The array is validated so a malformed payload degrades
# to "no section" instead of breaking the report.
EXPLAINED='[]'
if [[ -n "$CHANGES_LOG" && -r "$CHANGES_LOG" ]]; then
  EXPLAINER="$(plugin_root)/scripts/analysis/explain-deprecations.sh"
  if [[ -r "$EXPLAINER" ]]; then
    EXPLAINED="$(bash "$EXPLAINER" --file "$CHANGES_LOG" --json 2>/dev/null || echo '[]')"
    printf '%s' "$EXPLAINED" | jq empty 2>/dev/null || EXPLAINED='[]'
  fi
fi
EXPLAINED_N="$(printf '%s' "$EXPLAINED" | jq 'length' 2>/dev/null || echo 0)"

# Origin hygiene: manifest `origin_hygiene` wins, else a read-only
# origin-hygiene.sh --check. Rendered only when a baseline exists (never guessed).
HYG="$(printf '%s' "$M" | jq -c '.origin_hygiene // empty' 2>/dev/null || true)"
if [[ -z "$HYG" ]]; then
  HYG_SH="$(plugin_root)/scripts/env/origin-hygiene.sh"
  [[ -r "$HYG_SH" ]] && HYG="$(bash "$HYG_SH" --check --subject "$SUBJECT" --json 2>/dev/null || true)"
fi
printf '%s' "$HYG" | jq -e '.baseline != null and .clean != null' >/dev/null 2>&1 || HYG=""

# Pre-existing extension hygiene (lint-extension-metadata.sh): manifest
# `metadata_lint` first, else the state file. Stale when the subject changed
# since the lint ran (subject digest).
META_LINT="$(printf '%s' "$M" | jq -c '.metadata_lint // empty' 2>/dev/null || true)"
[[ -z "$META_LINT" && -r "$STATE_DIR/metadata-lint.json" ]] && META_LINT="$(jq -c . "$STATE_DIR/metadata-lint.json" 2>/dev/null || true)"
printf '%s' "$META_LINT" | jq -e '.tool == "lint-extension-metadata"' >/dev/null 2>&1 || META_LINT=""
META_LINT_STALE="false"
if [[ -n "$META_LINT" ]]; then
  _ld="$(printf '%s' "$META_LINT" | jq -r '.subject_digest // empty')"
  [[ -z "$_ld" || "$_ld" == "$(subject_digest "$SUBJECT")" ]] || META_LINT_STALE="true"
fi

# Verification: the manifest's `verification` keys win, else the state files.
V_PHPCS="$(printf '%s' "$M" | jq -c '.verification.phpcs_ruleset // empty' 2>/dev/null || true)"
[[ -z "$V_PHPCS" && -r "$STATE_DIR/phpcs-ruleset.json" ]] && V_PHPCS="$(jq -c . "$STATE_DIR/phpcs-ruleset.json" 2>/dev/null || true)"
V_HOOKS="$(printf '%s' "$M" | jq -c '.verification.commit_hooks // empty' 2>/dev/null || true)"
[[ -z "$V_HOOKS" && -r "$STATE_DIR/hooks-substitution.json" ]] && V_HOOKS="$(jq -c . "$STATE_DIR/hooks-substitution.json" 2>/dev/null || true)"
# Core matrix (verify-core-matrix.sh): manifest first, else the state file.
# Freshness is judged by the subject digest the run recorded.
V_MATRIX="$(printf '%s' "$M" | jq -c '.verification.core_matrix // empty' 2>/dev/null || true)"
[[ -z "$V_MATRIX" && -r "$(core_matrix_file "$SUBJECT")" ]] && V_MATRIX="$(jq -c . "$(core_matrix_file "$SUBJECT")" 2>/dev/null || true)"
printf '%s' "$V_MATRIX" | jq -e '.tool == "verify-core-matrix"' >/dev/null 2>&1 || V_MATRIX=""
# Negative controls (negative-control.sh): manifest first, else the state file.
V_NC="$(printf '%s' "$M" | jq -c '.verification.negative_controls // empty' 2>/dev/null || true)"
[[ -z "$V_NC" && -r "$(negative_controls_file "$SUBJECT")" ]] && V_NC="$(jq -c . "$(negative_controls_file "$SUBJECT")" 2>/dev/null || true)"
printf '%s' "$V_NC" | jq -e 'type == "array" and length > 0' >/dev/null 2>&1 || V_NC=""
CUR_DIGEST=""
[[ -n "$V_NC" ]] && CUR_DIGEST="$(subject_digest "$SUBJECT")"
# Baseline comparison recorded by run-phpunit.sh (null without a baseline).
T_BASE="$(printf '%s' "$TEST" | jq -c '.baseline // empty | select(type == "object")' 2>/dev/null || true)"
MATRIX_STALE="false"
if [[ -n "$V_MATRIX" ]]; then
  _md="$(printf '%s' "$V_MATRIX" | jq -r '.subject_digest // empty')"
  [[ -n "$_md" && "$_md" == "$(subject_digest "$SUBJECT")" ]] || MATRIX_STALE="true"
fi
if [[ -n "$V_MATRIX" && "$MATRIX_STALE" == "false" ]]; then
  _mv="$(printf '%s' "$V_MATRIX" | jq -r '.d10_support // empty')"
  if [[ -z "$D10" || "$D10" == "declared-not-verified" ]]; then
    case "$_mv" in verified-static|verified-static-above-floor|failed) D10="$_mv";; declared-not-verified) [[ -n "$D10" ]] || D10="$_mv";; esac
  fi
fi
D10_VERSIONS=""; D10_FLOOR=""
[[ -n "$V_MATRIX" ]] && D10_VERSIONS="$(printf '%s' "$V_MATRIX" | jq -r --arg p "$PMAJ" '[.legs[]? | select(.core | test("^\($p)(\\.|$)")) | (.version // .core)] | join(", ")')"
[[ -n "$V_MATRIX" ]] && D10_FLOOR="$(printf '%s' "$V_MATRIX" | jq -r '.d10_floor // empty')"

# The port record: the manifest's structured fields merged with the decision
# log (log-decision.sh) and the last Rector apply's rule counts. With no
# manifest at all (none given, none in the state dir) only the log and the
# Rector record are read.
PREC="$(port_record_json "$SUBJECT" "${MANIFEST:-/dev/null}" 2>/dev/null || true)"
printf '%s' "$PREC" | jq -e 'type == "object"' >/dev/null 2>&1 || PREC=""

# What the port cost so far (an estimate, port-cost.sh): no section without one.
COST="$(bash "$(dirname "${BASH_SOURCE[0]}")/port-cost.sh" --subject "$SUBJECT" --record --json 2>/dev/null || true)"
[[ -n "$COST" ]] && printf '%s' "$COST" | jq -e '.status == "ok" or .status == "partial"' >/dev/null 2>&1 || COST=""

{
  printf '# Port report — %s\n\n' "$NAME"
  printf '_Generated by drupilot — the at-a-glance record of what the "%s" phase did and why._\n\n' "$PHASE"

  printf '## Summary\n\n'
  printf '| | |\n|---|---|\n'
  printf '| Subject | `%s` (%s) |\n' "$NAME" "$TYPE"
  printf '| Phase | %s |\n' "$PHASE"
  [[ -n "$VERDICT" ]] && printf '| Assessment verdict | %s |\n' "$VERDICT"
  printf '| `core_version_requirement` | `%s` |\n' "$CORE"
  printf '| composer `require.php` | `%s` |\n' "$REQ_PHP"
  printf '| PHP target | %s |\n' "$PHP_TARGET"
  printf '| Version bump | %s |\n' "$BUMP"
  printf '| Preservation | %s%s |\n' "$PRESERVATION" "${TEST_STALE:+ (stale)}"
  printf '\n'

  printf '## Preservation gate\n\n%s\n\n' "$PRES_LINE"
  if [[ -n "$T_BASE" ]]; then
    # With test legs, this comparison is the CURRENT leg's (each leg's own
    # classes are listed under the legs above).
    [[ -z "$TEST_LEGS" ]] || printf '_The baseline comparison below is the CURRENT leg\x27s (the bed\x27s PHP)._\n\n'
    # The core the baseline ran on. On your own site already on the target
    # major (updated before its baseline, the 1.3 site test), a test the core
    # update broke and the port mended counts as "fixed", never as a
    # regression; on a test-bed that is what "fixed by the port" means.
    _bcore="$(jq -r '.core_version // empty' "$STATE_DIR/test-baseline.json" 2>/dev/null || true)"
    _broot="$(subject_project_root "$SUBJECT" 2>/dev/null || true)"
    if [[ -n "$_bcore" && "${_bcore%%.*}" == "$TMAJ" && -n "$_broot" && "$(testbed_kind "$_broot")" == "none" ]]; then
      printf '_The baseline ran on Drupal %s, the target major: what the core update itself broke shows here as fixed by the port, not as a regression. To compare with the old core, take the baseline before updating it (docs/guides/site-update.md)._\n\n' "$_bcore"
    elif [[ -n "$_bcore" ]]; then
      printf '_The baseline ran on Drupal %s, before the port._\n\n' "$_bcore"
    fi
    printf '%s' "$T_BASE" | jq -r '
      "Compared with the pre-port baseline (`run-phpunit.sh --baseline`, taken \(.taken_at // "?")): **\(.regressions | length)** regression(s), **\(.not_baselined // [] | length)** not baselined, **\(.pre_existing | length)** pre-existing failure(s), **\(.fixed | length)** test(s) fixed by the port."
        + (if .same_code then " _The baseline was taken on the current code, so it cannot show what the port changed._" else "" end) + "\n",
      ( if (.regressions | length) > 0 then "**Regressions** (passed before, or not in the baseline, and fail now):\n" + ([ .regressions[] | "- `\(.id // ("group " + .group + (if .dir then ", directory " + .dir else "" end)))` (\(.basis))" + (if .basis == "dir-crashed" then " — its PHPUnit run died without any result now, and it ran before the port" else "" end) + (if (.now // "") != "" then " — \(.now)" else "" end) ] | join("\n")) + "\n" else empty end ),
      ( if ((.not_baselined // []) | length) > 0 then "**Not baselined** (fail now; the baseline never meaningfully ran them, so they may be regressions):\n" + ([ .not_baselined[] | "- `\(.id // ("group " + .group + (if .dir then ", directory " + .dir else "" end)))`"
          + (if .basis == "baseline-not-installable" then " — before the port the module could not even be installed (\(.before // "?"))" elif .basis == "baseline-group-crashed" then " — its group, or its test directory, crashed before the port" elif .basis == "dir-crashed-baseline-crashed" then " — this directory crashed before the port too" elif (.basis | test("crashed")) then " — the whole group crashed before the port" else " (\(.basis))" end)
          + (if (.now // "") != "" then "; now: \(.now)" else "" end) ] | join("\n")) + "\n" else empty end ),
      ( if (.pre_existing | length) > 0 then "**Pre-existing failures** (already failing before the port):\n" + ([ .pre_existing[] | "- `\(.id // ("group " + .group + (if .dir then ", directory " + .dir else "" end)))`"
          + (if .basis == "baseline-group-crashed" then " — the whole group crashed before the port, so this test never ran then" elif (.basis | startswith("group")) then " — group-level failure" else "" end)
          + (if .message_changed == true then " — **fails differently now** (before: \(.before // "?"); now: \(.now // "?")): review it" elif (.now // "") != "" then " — \(.now)" else "" end) ] | join("\n")) + "\n" else empty end )
    ' 2>/dev/null || true
  fi
  if [[ -n "$D10" ]]; then
    printf '> Drupal %s compatibility: **%s**. ' "$PMAJ" "$D10"
    case "$D10" in
      declared-not-verified) printf 'The `^%s` half is declared, not verified — run `verify-core-matrix.sh` (static check on a Drupal %s core) and install/test on Drupal %s before relying on it.' "$PMAJ" "$PMAJ" "$PMAJ";;
      verified-static) printf 'PHPStan + `php -l` are clean on Drupal %s (static verification by `verify-core-matrix.sh`); the runtime (the test suite) was not exercised on Drupal %s.' "${D10_VERSIONS:-$PMAJ}" "$PMAJ";;
      verified-static-above-floor) printf 'PHPStan + `php -l` are clean on Drupal %s only (static verification by `verify-core-matrix.sh`); the declared floor **Drupal %s was not checked**, so an API added after it would still fatal there. Check it with `verify-core-matrix.sh --cores %s` or raise the floor; the runtime (the test suite) was not exercised on Drupal %s.' "${D10_VERSIONS:-$PMAJ}" "${D10_FLOOR:-$PMAJ.0}" "${D10_FLOOR:-$PMAJ.0}" "$PMAJ";;
      failed) printf '**The static check on Drupal %s found incompatibilities** — fix them the Drupal %s-safe way, raise the floor, or drop to `^%s` (see "Core matrix" below).' "${D10_VERSIONS:-$PMAJ}" "$PMAJ" "$TMAJ";;
    esac
    printf '\n\n'
  fi

  printf '## What changed\n\n'
  # What the pass rewrote, and what the port still changes: a rewrite that was
  # reverted (or redone by hand) is not part of the port.
  printf '### Rector (official pass)\n\n%s file(s) rewritten.' "$RECTOR_FILES"
  [[ -z "$FILES_CHANGED" ]] || printf ' The port as a whole changes %s file(s)%s.' "$FILES_CHANGED" \
    "$([[ "$REVERTS" == "0" ]] || printf ' (%s Rector change(s) reverted, see the decision log)' "$REVERTS")"
  printf '\n\n'

  printf '### Digests layer (AI-generated, unlicensed)\n\n'
  if [[ "$(printf '%s' "$M" | jq -r '.digests.skipped // false' 2>/dev/null)" == "true" ]]; then
    printf '_Skipped._\n\n'
  elif [[ "$(printf '%s' "$M" | jq -r '((.digests.applied // []) | length) + ((.digests.rejected // []) | length)' 2>/dev/null)" == "0" && "$(printf '%s' "$M" | jq -r '.digests.skipped' 2>/dev/null)" == "false" ]]; then
    printf '_It ran and changed nothing._\n\n'
  else
    printf '**Applied rules:**\n\n'; mlist '.digests.applied' | bullets; printf '\n'
    printf '**Rejected rules (with reason):**\n\n'
    printf '%s' "$M" | jq -r '.digests.rejected // [] | .[]? | "- `\(.rule // "?")` — \(.reason // "rejected")"' 2>/dev/null | { grep . || printf '_none_\n'; }
    printf '\n'
  fi

  printf '### Manual edits\n\n'
  # Items may be a plain string or an object {edit, why?, change_record?}; a
  # generated manifest says null when it cannot tell (no git history, or a
  # Rector record without its files).
  if [[ "$(printf '%s' "$M" | jq -r 'has("manual_edits") and .manual_edits == null' 2>/dev/null)" == "true" ]]; then
    printf '_Unknown: no git history to compare with, or a Rector record that does not list its files._\n'
  else
  printf '%s' "$M" | jq -r '
    ((.rationale_stale // []) | if type == "array" then . else [] end) as $stale
    | (.manual_edits // []) | .[]? |
    if type == "string" then "- " + .
    else "- " + (.edit // .what // "edit")
         + (if (.why // "") != "" then " — _why:_ " + .why
            + (if ((.edit // "") as $e | $stale | index($e)) != null then " _(given before the file last changed)_" else "" end) else "" end)
         + (if (.change_record // "") != "" then " ([change record](" + .change_record + "))" else "" end)
    end
  ' 2>/dev/null | { grep . || printf '_none_\n'; }
  fi
  # The why of a file the rationale names that is not listed above: one that
  # Rector, the attribute pass or a codemod changed too, or any file when the
  # manifest could not tell the manual edits (no git history).
  _also="$(printf '%s' "$M" | jq -r '
    (.manual_edits | if type == "array" then [.[] | if type == "string" then . else (.edit // empty) end] else null end) as $me
    | ((.rationale_stale // []) | if type == "array" then . else [] end) as $stale
    | (.rationale // {}) | if type == "object" then . else {} end | to_entries[]
    | select((.key | test("^W-[0-9a-f]+$") | not) and ($me == null or (.key as $k | $me | index($k)) == null))
    | "- `\(.key)`" + (if $me == null then "" else " (changed by Rector, the attribute pass or a codemod too)" end) + " — _why:_ \(.value)"
      + (if (.key as $k | $stale | index($k)) != null then " _(given before the file last changed)_" else "" end)
  ' 2>/dev/null || true)"
  [[ -z "$_also" ]] || printf '\n_Also explained:_\n\n%s\n' "$_also"
  printf '\n'
  printf '### Remaining deprecations\n\n'
  if [[ "$DEPR" =~ ^[0-9]+$ ]]; then
    printf '%s to fix for Drupal %s.' "$DEPR" "$TMAJ"
    [[ ! "$SOFT_DEPR" =~ ^[1-9][0-9]*$ ]] || printf ' %s more still work on every Drupal %s core and are only reported (removed in a later major).' "$SOFT_DEPR" "$TMAJ"
    printf '\n\n'
  else
    printf '%s\n\n' "$DEPR"
  fi

  # A generated manifest (manifest.sh, schema 1): the worklist by lane and
  # status, the codemods in effect, and the rationale the model gave per item.
  if [[ "$(printf '%s' "$M" | jq -r '(.worklist.by_lane_status // null) | type == "object"' 2>/dev/null)" == "true" ]]; then
    printf '### Worklist (lane × status)\n\n'
    printf '%s' "$M" | jq -r '
      ["rector", "rector-custom", "codemod", "ai-templated", "ai-free", "test-adapt", "human", "deferred"] as $order
      | .worklist.by_lane_status as $t
      | ([$t[] | keys[]] | unique) as $st
      | if ($t | length) == 0 then "_no item_"
        else ( "| Lane | " + ($st | join(" | ")) + " |",
               "|---|" + ($st | map("---:") | join("|")) + "|",
               ( [$order[] | select($t[.] != null)] + ([$t | keys[] ] - $order) | .[]
                 | . as $l | "| `\($l)` | " + ($st | map(($t[$l][.] // 0) | tostring) | join(" | ")) + " |" ) )
        end' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
    if [[ "$(printf '%s' "$M" | jq -r '(.codemods // []) | length' 2>/dev/null)" != "0" ]]; then
      printf '**Codemods applied:**\n\n'
      printf '%s' "$M" | jq -r '.codemods[] | "- `\(.recipe)` (\(.version)) on `\(.file)`"' 2>/dev/null || true
      printf '\n'
    fi
    # An error still open that nobody explained: the table alone hid it.
    if [[ "$(printf '%s' "$M" | jq -r '[(.worklist.items // [])[] | select(.blocking == true and .status == "open" and .rationale == null)] | length' 2>/dev/null)" =~ ^[1-9] ]]; then
      printf '**Errors left open, with no explanation:**\n\n'
      printf '%s' "$M" | jq -r '.worklist.items[] | select(.blocking == true and .status == "open" and .rationale == null) | "- `\(.id)` (\(.lane), `\(.file)`, \(.findings) finding(s))"' 2>/dev/null || true
      printf '\n_Fix each one, or say why it stays (manifest.sh --rationale). An error left open does not block the port by itself: the blockers are in port-summary.sh._\n\n'
    fi
    # The why of the items still in the worklist, and of the items the port
    # resolved (manifest.sh: worklist.resolved); a manual edit's why is under
    # "Manual edits".
    if [[ "$(printf '%s' "$M" | jq -r '[(.worklist.items // [])[] | select(.rationale != null)] + (.worklist.resolved // []) | length' 2>/dev/null)" != "0" ]]; then
      printf '**Why (per item):**\n\n'
      printf '%s' "$M" | jq -r '.worklist.items[] | select(.rationale != null) | "- `\(.id)` (\(.lane), `\(.file)`): \(.rationale)"' 2>/dev/null || true
      printf '%s' "$M" | jq -r '(.worklist.resolved // [])[] | "- `\(.id)` (resolved by the port; \(.lane), `\(.file)`): \(.rationale)"' 2>/dev/null || true
      printf '\n'
    fi
  fi

  # The PHP window (manifest.sh's php_window): the php -l legs, the
  # compile-time deprecations, and the constructs left for a person.
  if [[ "$(printf '%s' "$M" | jq -r '.php_window | type == "object"' 2>/dev/null)" == "true" ]]; then
    printf '### PHP window\n\n'
    printf '%s' "$M" | jq -r '
      .php_window as $p
      | "Floor PHP `\($p.floor // "?")`, target PHP `\($p.target // "?")`"
        + (if ($p.window // null) != null then ", window `\($p.window | join(", "))`." else "." end) + "\n",
        (if $p.lint == null then "_php -l was not run on the window._\n"
         elif $p.lint.status == "skipped" then "_php -l was not run on the window (no Docker daemon, or no PHP image could be pulled)._\n"
         else ( (if $p.lint.status == "error" then "**php -l could not run on the window** (every run failed or timed out).\n" else empty end),
                "| PHP | php -l | Errors | Deprecations |", "|---|---|---:|---:|",
                ($p.lint.legs[] | "| \(.php) | \(.status) | \(.errors // 0) | \(.deprecations // 0) |"), "" ) end),
        (if (($p.lint.deprecations // []) | length) > 0
         then ("**Compile-time deprecations:**\n",
               ($p.lint.deprecations[] | "- PHP \(.php) `\(.file):\(.line // "-")` — \(.message)"), "")
         else empty end),
        (if ($p.phpcompat // null) == null then empty
         else ($p.phpcompat as $c
               | "PHPCompatibility" + (if $c.version then " `\($c.version)`" else "" end)
                 + (if $c.alpha == true then " (an alpha release: its findings never block)" else "" end)
                 + (if $c.test_version then ", testVersion `\($c.test_version)`" else "" end) + ": "
                 + (if $c.status == "ok" then
                      "\($c.counts.floor // 0) above the floor, \($c.counts.removed // 0) removed, \($c.counts.deprecated // 0) deprecated"
                      + (if ($c.counts.covered // 0) > 0 then " (and \($c.counts.covered) a catalog row already covers)" else "" end) + "."
                    elif $c.status == "degraded" then
                      "**degraded** (\($c.reason // "unknown")): the heuristic scan stood in"
                      + (if $c.fallback_floor then ", floor PHP `\($c.fallback_floor)`." else "." end)
                    else "not run (\($c.reason // "skipped"))." end) + "\n") end),
        (if (($p.unsearched // []) | length) > 0
         then "Not searched for (no pattern; `php -l` and PHPStan may still report them): \([$p.unsearched[] | "`\(.)`"] | join(", ")).\n"
         else empty end),
        (if (($p.items // []) | length) == 0 then "No construct of the window is left for a person.\n"
         else ("**Left for a person:**\n",
               ($p.items[] | "- \(if .blocking then "**blocking** " else "" end)`\(.file)` (\(.reason); \(.status))"
                 + ([.findings[] | "\n    - `\(.rule)` line \(.line // "-"): \(.message)"] | join(""))), "")
         end)
    ' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
  fi

  if [[ "$(printf '%s' "$M" | jq -r 'has("port_safety")' 2>/dev/null)" == "true" ]]; then
    printf '### Port-safety checks\n\n'
    printf '%s' "$M" | jq -r '
      .port_safety as $p
      | "\($p.errors // 0) error(s), \($p.warnings // 0) warning(s)"
        + (if ($p.base // "") != "" then " — attributed against `\($p.base)`." else "." end) + "\n",
        ( ($p.findings // [])[]
          | "- **\(.severity)** `[\(.check)]` `\(.file):\(.line)`"
            + (if .introduced == true then " (introduced by the port)" else "" end)
            + " — \(.message)" )
    ' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
  fi

  if [[ "$(printf '%s' "$M" | jq -r 'has("signature_changes")' 2>/dev/null)" == "true" ]]; then
    printf '### Core signature changes\n\n'
    printf '%s' "$M" | jq -r '
      .signature_changes as $s
      | "\($s.errors // 0) error(s), \($s.warnings // 0) warning(s), \($s.infos // 0) info"
        + (if ($s.core_floor // "") != "" then " — judged at core floor `\($s.core_floor)`." else "." end) + "\n",
        ( ($s.findings // [])[]
          | "- **\(.severity)** `[signature:\(.id)]` `\(.file):\(.line)` — \(.message)"
            + (if (.fix // "") != "" and .severity != "info" then "\n    - Fix: \(.fix)" else "" end)
            + (if (.change_record // "") != "" then "\n    - Learn more: \(.change_record)" else "" end) )
    ' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
  fi

  if [[ "$(printf '%s' "$M" | jq -r '.soft_deprecations | type == "object"' 2>/dev/null)" == "true" ]]; then
    printf '### Soft deprecations (policy: `%s`)\n\n' "$(mget '.soft_deprecations.policy' 'report')"
    printf '_Deprecated APIs that are removed only in a later major, so they keep working on every core of the target major. `DRUPILOT_SOFT_DEPRECATIONS` decides what Phase 1 does with them: `report` lists them here, `defer` hands them to Phase 2, `fix` fixes them when the replacement exists at the declared core floor._\n\n'
    printf '%s' "$M" | jq -r '
      .soft_deprecations as $c
      | ([ ($c.symbols // [])[] | select(.class == "soft") ]) as $soft
      | ([ ($c.symbols // [])[] | select(.class == "hard" or .class == "unknown") ]) as $left
      | (if ($soft | length) == 0 then "_none_"
         else ( "| Symbol | Deprecated in | Removed in | Effort | Occurrences | Action |",
                "|---|---|---|---|---|---|",
                ( $soft[] | "| `\(.symbol)` | \(.deprecated_in // "?") | \(.removed_in // "?") | \(.effort // "n/a") | \(.occurrences // 1) | \(.action) |" ) )
         end),
        (if ($left | length) > 0
         then "\n**Hard or unknown deprecations still reported (blocking):** "
              + ([ $left[] | "`\(.symbol)` (\(.class), \(.occurrences // 1)x)" ] | join(", "))
         else empty end)
    ' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
  fi

  # Structured outcome fields (manifest + decision log, common.sh
  # port_record_json). Each section renders only when it has content.
  if [[ -n "$PREC" ]]; then
    printf '%s' "$PREC" | jq -r '
      def cell: if . == null or . == "" then "—" else tostring | gsub("\\|"; "\\|") | gsub("\r?\n"; " ") end;
      def short: tostring | split("\\") | last;
      def at: if (.file // "") != "" then " (`\(.file)`)" else "" end;
      walk(if type == "string" then gsub("\r?\n"; " ") else . end)
      | ([.rector_reversions[] | .rule | short]) as $rev
      | (if (.rector_rules | length) > 0 or (.rector_reversions | length) > 0 then
          "### Rector rules and reversions\n",
          (if (.rector_rules | length) > 0 then
             "| Rule | Pass | Files changed | Reverted |", "|---|---|---|---|",
             (.rector_rules[] | .rule as $r
              | "| `\($r)` | \(if (.passes | length) > 0 then (.passes | join(", ")) else "n/a" end) | \(.hits // "n/a") | \([$rev[] | select(. == $r)] | length) |"),
             (if .rector_rules_source == "run-rector" then "\n_Rule counts from the last `run-rector.sh --apply` that changed files._" else empty end),
             ""
           else empty end),
          (if (.rector_reversions | length) > 0 then
             "**Reverted Rector changes** (undone by hand):\n",
             (.rector_reversions[] | "- `\(.rule | short)`\(at) — _why:_ \(.why // .what // "not recorded")"),
             ""
           else empty end)
        else empty end),
        (if (.post_port_fixes | length) > 0 then
          "### Post-port fixes\n",
          "_Problems found after the first pass of the port (by validation, the tests or the running site), and how they were fixed._\n",
          (.post_port_fixes[] | "- \(.fix)\(at)"
             + (if (.why // "") != "" then " — _why:_ \(.why)" else "" end)
             + (if (.detected_by // "") != "" then " (found by \(.detected_by))" else "" end)),
          ""
        else empty end),
        (if (.behavior_changes | length) > 0 then
          "## Behavior changes to review in the PR\n",
          "| Change | Why | How to review |", "|---|---|---|",
          (.behavior_changes[] | "| \(.change | cell)\(at) | \(.why | cell) | \(.review_hint | cell) |"),
          ""
        else empty end),
        (if (.preexisting_bugs | length) > 0 then
          "## Pre-existing bugs (not fixed by the port)\n",
          (.preexisting_bugs[] | "- \(.issue)\(at)" + (if (.note // "") != "" then " — \(.note)" else "" end)),
          ""
        else empty end),
        (if (.tooling_deviations | length) > 0 then
          "## Tooling and flow deviations\n",
          "_Where the port did not follow a tool'"'"'s output or the prescribed flow._\n",
          (.tooling_deviations[] | "- \(.what)"
             + (if (.kind // "") != "" then " [\(.kind)\(if (.script // "") != "" then ": `\(.script)`" else "" end)]" else "" end)
             + " — _why:_ \(.why // "not recorded")"),
          ""
        else empty end),
        (if (.validation | length) > 0 or (.test_adaptations | length) > 0 then
          "## How it was validated\n",
          (.validation[] | "- \(.)"),
          (if (.test_adaptations | length) > 0 then
             "\n**Test adaptations** (form only, never what a test verifies):\n",
             (.test_adaptations[] | "- \(.what)\(at) — _why:_ \(.why // "not recorded")")
           else empty end),
          ""
        else empty end)
    ' 2>/dev/null || true
    if [[ "$(printf '%s' "$PREC" | jq -r '.decisions // 0' 2>/dev/null)" != "0" ]]; then
      printf '## Decision log\n\n%s decision(s) were logged for this module as they happened (`log-decision.sh`): see `%s`.\n\n' \
        "$(printf '%s' "$PREC" | jq -r '.decisions')" "$(dirname "$(decisions_log_file "$SUBJECT")")/decisions.md"
    fi
  fi

  # Learned patterns (patterns.sh): only when the manifest carries them.
  LP="$(printf '%s' "$M" | jq -c '.learned_patterns // empty | select(type == "object")' 2>/dev/null || true)"
  if [[ -n "$LP" ]]; then
    printf '%s' "$LP" | jq -r '
      def cell: if . == null or . == "" then "—" else tostring | gsub("\\|"; "\\|") | gsub("\r?\n"; " ") end;
      (.scan // {}) as $s | (.recorded // []) as $r
      | "## Learned patterns\n",
        "_Pitfalls earlier ports of this project hit (`patterns.sh`, catalog `\($s.catalog // "n/a")`), checked before this port._\n",
        (if ($s.by_pattern // [] | length) > 0 then
           "| Pattern | Kind | Hits before the port | Fix that worked before | Learned from |", "|---|---|---|---|---|",
           ($s.by_pattern[] | "| `\(.id)` | \(.kind // "other") | \(.hits) | \(.fix | cell) | \(if .source.module then "\(.source.module)\(if .source.layer != null then " (layer \(.source.layer))" else "" end)" else "—" end) |"),
           ""
         elif $s.catalog_exists == true then "No known pattern matched this module (\($s.patterns // 0) checked).\n"
         else "No pattern catalog existed yet.\n" end),
        (if ($r | length) > 0 then "**Recorded from this port:** " + ([$r[] | "`\(.)`"] | join(", ")) else empty end)
    ' 2>/dev/null || true
    printf '\n'
  fi

  if [[ "$EXPLAINED_N" -gt 0 ]]; then
    printf '## Core API changes on the way to Drupal %s, explained\n\n' "$TMAJ"
    printf '_A best-effort teaching aid: each recognized change with what moved, the fix, and a drupal.org change record. Not exhaustive — see the patch for the exact diff._\n\n'
    printf '%s' "$EXPLAINED" | jq -r --arg tm "$TMAJ" '
      ({"messenger":"Messenger","routing-url":"Routing & URLs","date":"Date & time formatting",
        "entity-api":"Entity API","database-api":"Database API","time":"Time service",
        "dependency-injection":"Dependency injection","forms":"Forms & controllers","twig":"Twig 3",
        "jquery-ui":"jQuery UI","ckeditor":"CKEditor 5","assertion":"Assertions",
        "phpunit":"PHPUnit 10/11","update-hooks":"Update hooks","port-safety":"Port safety",
        "serialization":"Serialization (DependencySerializationTrait)",
        "signature-change":"Core signature changes",
        "soft-deprecation":"Soft deprecations (still work on Drupal \($tm))","removed-api":"Removed APIs","other":"Other"}) as $t
      | group_by(.category)[]
      | "### " + ($t[(.[0].category)] // (.[0].category)) + "\n\n"
        + ( map("- **\(.symbol)** (\(.hits) hit(s)) — \(.why)\n    - Fix: \(.fix)\n    - Learn more: \(.change_record)") | join("\n") )
        + "\n"
    ' 2>/dev/null || true
    printf '\n'
  fi

  NEXTM="$(next_major_section "$(next_major_removals "$SUBJECT" "$TMAJ")")"
  [[ -z "$NEXTM" ]] || printf '%s\n\n' "$NEXTM"

  if [[ -n "$HYG" ]]; then
    printf '## Origin hygiene\n\n'
    printf '%s' "$HYG" | jq -r '
      (if .clean then "No drupilot residue in the origin checkout `\(.origin)` (compared with the baseline taken before placement)."
       else "**drupilot left residue in the origin checkout** `\(.origin)` — nothing was deleted; review it:" end),
      ((.attributable // [])[] | "- `?? \(.)`"),
      (if (.placement == "copy") and ((.changed_tracked // []) | length > 0)
       then "- tracked files changed although placement is `copy`: " + ((.changed_tracked | map("`" + . + "`")) | join(", "))
       else empty end),
      (if ((.other // []) | length) > 0
       then "\nOther new untracked entries (not attributed to drupilot): " + ((.other | map("`" + . + "`")) | join(", "))
       else empty end)
    ' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
  fi

  if [[ -n "$META_LINT" ]]; then
    printf '## Pre-existing hygiene (not fixed in Phase 1)\n\n'
    if [[ "$META_LINT_STALE" == "true" ]]; then
      printf '_Stale: the subject changed after this lint (%s); re-run `lint-extension-metadata.sh`._\n\n' "$(printf '%s' "$META_LINT" | jq -r '.generated_at // "unknown time"')"
    fi
    printf '%s' "$META_LINT" | jq -r '
      if (.findings | length) == 0 then "No metadata hygiene finding (`lint-extension-metadata.sh`)."
      else
        "Reported, not changed by the port: fix them in a follow-up (or Phase 2). Errors \(.totals.error), warnings \(.totals.warn), info \(.totals.info).\n",
        "| Severity | Check | Where | Finding | Suggested fix |", "|---|---|---|---|---|",
        (.findings[] | "| \(.severity) | \(.check) | `\(.file):\(.line)` | \(.message | gsub("\\|"; "\\|")) | \(.suggestion | gsub("\\|"; "\\|")) |")
      end' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
  fi

  if [[ -n "$V_MATRIX" ]]; then
    printf '## Core matrix\n\n'
    if [[ "$MATRIX_STALE" == "true" ]]; then
      printf '_Stale: the subject changed after this run (%s); re-run `verify-core-matrix.sh` before relying on it._\n\n' "$(printf '%s' "$V_MATRIX" | jq -r '.generated_at // "unknown time"')"
    fi
    printf '%s' "$V_MATRIX" | jq -r --arg p "$PMAJ" '
      "Static verification (PHPStan level \(.level // "?") + `php -l`) on every declared core — verdict **\(.verdict)**, Drupal \($p) support **\(.d10_support)**.\n",
      "| Core | Role | Result | Leg-only PHPStan errors | php -l |",
      "|---|---|---|---|---|",
      ( .legs[]? | "| \(.version // .core) | \(.role) | \(.status)" + (if .reason then " — \(.reason)" else "" end)
          + " | \(.phpstan.incompatible // 0) incompatible, \(.phpstan.deprecations // 0) deprecation(s), \(.phpstan.sandbox_missing_dependency // 0) missing dependency (sandbox), \(.phpstan.test_only // 0) test-only, \(.phpstan.advisory // 0) advisory, \(.phpstan.tolerated // 0) runtime-tolerated"
          + " | " + ([.lint[]? | "PHP \(.php): \(.status)"] | join(", ")) + " |" ),
      ( [ .legs[]? | (.version // .core) as $v | .phpstan.findings[]? | select(.kind == "incompatible")
          | "- `\(.file):\(.line)` (Drupal \($v)) — \(.message | split("\n")[0])" ] | if length > 0 then "\n**Incompatibilities:**\n" + join("\n") else empty end ),
      ( [ .legs[]? | (.version // .core) as $v | .phpstan.findings[]? | select(.kind == "tolerated")
          | "- `\(.file):\(.line)` (Drupal \($v)) — \(.message | split("\n")[0])" ] | if length > 0 then "\n**Runtime-tolerated (not an incompatibility; review):**\n" + join("\n") else empty end ),
      ( [ .legs[]? | .lint[]? | .php as $p | .files[]? | "- `\(.file)` (PHP \($p)) — \(.error)" ] | if length > 0 then "\n**Lint failures:**\n" + join("\n") else empty end )
    ' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
  fi

  printf '## Verification\n\n'
  printf '| Check | Result |\n|---|---|\n'
  if [[ -n "$V_MATRIX" ]]; then
    printf '| Core matrix | %s (Drupal %s support: %s)%s |\n' "$(printf '%s' "$V_MATRIX" | jq -r '[.legs[]? | "\(.version // .core): \(.status)"] | join(", ")')" "$PMAJ" \
      "$(printf '%s' "$V_MATRIX" | jq -r '.d10_support // "n/a"')" "$([[ "$MATRIX_STALE" == "true" ]] && printf ' — stale')"
  else
    printf '| Core matrix | n/a (verify-core-matrix.sh has not run for this subject) |\n'
  fi
  if [[ -n "$V_PHPCS" ]]; then
    printf '%s' "$V_PHPCS" | jq -r '
      "| PHPCS ruleset | "
      + (if .source == "project" then "project ruleset `\(.ruleset)` (found in the \(.location // "?"))"
         elif .source == "explicit" then "explicit ruleset `\(.ruleset)`"
         elif .source == "fallback" then "drupilot default (Drupal, DrupalPractice), because the project ruleset `\(.ruleset)` could not be used: \(.fallback_reason // "unknown reason")"
         else "drupilot default (Drupal, DrupalPractice); the subject ships no ruleset of its own" end)
      + "; testVersion `\(.test_version // "n/a")` (\(.test_version_source // "n/a")) |"' 2>/dev/null || printf '| PHPCS ruleset | _unreadable_ |\n'
  else
    printf '| PHPCS ruleset | n/a (run-phpcs.sh has not run for this subject) |\n'
  fi
  if [[ -n "$V_HOOKS" ]]; then
    printf '%s' "$V_HOOKS" | jq -r '
      if (.ran // null) == null then
        "| Commit hooks | " + (.note // (if (.bypassed // false) then "bypassed (no substitution recorded)" else "ran normally on commit" end)) + " |"
      else
        "| Commit hooks | "
        + ([.managers[]? | .name] | if length == 0 then "none detected" else "hook manager(s): " + join(", ") end)
        + "; the hook was substituted by: "
        + ([.ran[] | "\(.kind) (\(.status))"] | join(", "))
        + (if (.uncovered | length) > 0 then "; NOT covered: " + ([.uncovered[] | "\(.manager): \(.task)"] | join(", ")) else "" end)
        + (if .all_green then "" else " — **not all green**" end) + " |"
      end' 2>/dev/null || printf '| Commit hooks | _unreadable_ |\n'
  else
    printf '| Commit hooks | n/a (no hook substitution recorded) |\n'
  fi
  if [[ -n "$V_NC" ]]; then
    printf '%s' "$V_NC" | jq -r --arg d "$CUR_DIGEST" '
      "| Negative controls | \(length) recorded: \([.[] | select(.verdict == "effective")] | length) effective, \([.[] | select(.verdict == "ineffective")] | length) ineffective, \([.[] | select(.verdict == "error")] | length) error"
      + (if ([.[] | select(.verdict == "ineffective")] | length) > 0 then " — **an ineffective test does not guard its change**" else "" end)
      + (if ([.[] | select((.subject_digest // "") != "" and $d != "" and .subject_digest != $d)] | length) > 0 then " (some are stale)" else "" end) + " |"' 2>/dev/null \
      || printf '| Negative controls | _unreadable_ |\n'
  else
    printf '| Negative controls | n/a (negative-control.sh has not run for this subject) |\n'
  fi
  printf '\n'
  if [[ -n "$V_NC" ]]; then
    printf '### Negative controls\n\n'
    printf '_Each new test must fail when the change it guards is undone and pass once the code is restored byte for byte (`negative-control.sh`)._\n\n'
    printf '| Test | Guards | Undone by | Verdict |\n|---|---|---|---|\n'
    printf '%s' "$V_NC" | jq -r --arg d "$CUR_DIGEST" '.[] |
      "| `\(.test)` (\(.type)) | \(.label // "—") | "
      + (if .mutation.kind == "patch" then "patch `\(.mutation.patch | split("/") | last)`" else "`git \(.mutation.ref)` of " + ((.mutation.paths // []) | map("`" + . + "`") | join(", ")) end)
      + " | "
      + (if .verdict == "effective" then "✅ effective (\(.red_tests | length) red)"
         elif .verdict == "ineffective" then "❌ **ineffective** — strengthen the test"
         else "⚠️ error — \(.reason // "inconclusive")" end)
      + (if (.subject_digest // "") != "" and $d != "" and .subject_digest != $d then " _(stale: the code changed since)_" else "" end)
      + " |"' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
  fi

  printf '## Deferred to Phase 2 (the Drupal %s way)\n\n' "$TMAJ"; mlist '.deferred_to_phase2' | bullets; printf '\n'

  if [[ -n "$COST" ]]; then
    printf '## Approximate cost\n\n'
    printf '%s' "$COST" | jq -r "$(port_cost_jq_defs)"'
      cost_line,
      "",
      "| Model | Requests | Input | Cache read | Cache write | Output | Cost |",
      "|---|---|---|---|---|---|---|",
      (.models[] | "| \(.model) | \(.requests) | \(.input | cost_tokens_text) | \(.cache_read | cost_tokens_text) | \(.cache_write | cost_tokens_text) | \(.output | cost_tokens_text) | \(if .cost_usd == null then "no known price" else (.cost_usd | cost_usd_text) end) |"),
      "",
      "_The requests in which drupilot worked on this subject, up to this report; a later step adds to it (`port-cost.sh`). Read from the Claude Code transcripts of this machine; nothing is sent anywhere._"' 2>/dev/null || printf '_unreadable_\n'
    printf '\n'
  fi

  printf '## Artifacts\n\n'
  if [[ -n "$PATCH" ]]; then
    printf -- '- Patch: `%s` — apply elsewhere with `git apply %s`.\n' "$PATCH" "$PATCH"
  fi
  printf -- '- Regenerate a patch any time (local or issue-comment) with `/drupilot-patch` — no contribution required.\n'
  printf -- '- Run or re-run the suite with `/drupilot-test`; check state with `/drupilot-status`.\n'
} > "$REPORT"

log_ok "Port report written: $REPORT"

# Record the stage the manifest's phase completed (port -> ported, refactor ->
# refactored) in the subject's state.json, so /drupilot-status and the router
# stop recommending a step already done. Only a manifest given with
# --manifest counts: a report rendered from the state dir's records nothing.
# Never fails the report.
if [[ "$MANIFEST_GIVEN" == "1" && -n "$MANIFEST" && -r "$MANIFEST" ]]; then
  case "$(stage_normalize "$PHASE")" in
    ported|refactored)
      phase_record "$SUBJECT" "$PHASE" 2>/dev/null \
        && log_info "Recorded stage '$(stage_normalize "$PHASE")' for $(basename "$SUBJECT")." \
        || log_warn "Could not record the '$PHASE' stage in $(subject_state_file "$SUBJECT")."
      ;;
  esac
fi

# Refresh the machine summary next to the report (port-summary.json: the JSON
# a wrapper reads instead of this Markdown). Best effort: never fails the report.
bash "$(dirname "${BASH_SOURCE[0]}")/port-summary.sh" --subject "$SUBJECT" --output "$OUT_ABS" --json >/dev/null 2>&1 \
  || log_warn "Could not refresh $OUT_ABS/port-summary.json (run port-summary.sh --subject $SUBJECT --write)."
# The modules and themes of one site share its artifacts directory, where each
# report overwrites the last one: the module's own copy stays.
_mn="$(subject_machine_name "$SUBJECT" 2>/dev/null || true)"
case "$OUT_ABS" in
  */modules/*) :;;
  *) if [[ -n "$_mn" && "$OUT_ABS" == "$(project_artifacts_dir "$SUBJECT")" ]]; then
       { mkdir -p "$OUT_ABS/modules/$_mn" && cp "$REPORT" "$OUT_ABS/modules/$_mn/port-report.md"; } 2>/dev/null \
         || log_warn "Could not keep $OUT_ABS/modules/$_mn/port-report.md."
     fi;;
esac
printf '%s\n' "$REPORT"
exit 0
