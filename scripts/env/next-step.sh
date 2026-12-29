#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/env/next-step.sh
# Single source of truth for the "what should I do next?" ladder, so the router
# (/drupilot) and /drupilot-status recommend the SAME step instead of each
# restating the rules in prose (which drift apart).
#
# It reads the per-project state (assess.json, the stages in state.json — or the
# legacy phase marker — last-test.json,
# the lockfile) and the subject facts (extension? type? DDEV configured?), and
# the four readiness booleans — either passed in by a caller that already ran
# `preflight --json`, or read by this script itself with --from-preflight. It
# emits the single recommended next step + a human reason.
#
# Ladder (PROMPT 4.4): doctor -> setup -> assess -> port -> [refactor] -> test
#                      -> [contribute]. refactor and contribute are opt-in;
#                      contribute is left out for an extension versioned inside
#                      its Drupal site's own repository (the site's custom code).
# A directory that is not an extension but holds two or more (a folder of
# modules) gets `layers` (/drupilot-layers <dir> plan) instead: it is a set.
#
# Usage:
#   next-step.sh --subject DIR
#                [--ready-analyze BOOL] [--ready-setup BOOL]
#                [--ready-test BOOL] [--ready-contribute BOOL]
#                [--from-preflight] [--json|--human]
#   BOOL is true|false (also 1/0, yes/no, on/off).
#   --subject DIR     defaults to the current directory; a value that is not a
#                     directory (e.g. a router mode word such as "auto" passed
#                     as $1) falls back to it with a warning on STDERR.
#   --from-preflight  run `preflight.sh --profile all --json` once (~0.5 s) and
#                     take every readiness value NOT given explicitly from its
#                     `.ready` object. Use it from a load-time !`...` line, where
#                     the caller cannot substitute values it parsed earlier.
#                     (`--ready-from-preflight` is an accepted alias.)
#   An unparseable BOOL (e.g. an unsubstituted "<ready.analyze>" placeholder) is
#   treated as unknown: a warning goes to STDERR and the value is filled from
#   preflight as if --from-preflight had been given. Readiness that stays
#   unknown (no flag, or preflight/jq unavailable) defaults to true (the ladder
#   then just skips the /drupilot-doctor recommendation).
#
# Output:
#   --json (default) -> {next, command, reason, phase, assessed, effort,
#                        ddev_configured, ddev_running, tests, preservation,
#                        is_extension, type, state_file,
#                        environment_removed}
#                       phase is the stage recorded in the subject's state.json
#                       (the per-module registry, scripts/env/state.sh); effort
#                       is the assessment's S/M/L/XL; state_file is null while
#                       no state.json exists. environment_removed is true
#                       after /drupilot-clean (until the next setup) or when
#                       a drupilot test-bed lost its vendor/; next is then
#                       setup.
#   --human          -> a one-line "Next: <command> — <reason>" on STDOUT.
#
# Exit codes: 0 ok · 1 usage/error. (Read-only: never mutates anything.)
# =============================================================================
set -euo pipefail

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SUBJECT=""
# Readiness starts empty (= not given); see the defaulting below.
R_ANALYZE=""; R_SETUP=""; R_TEST=""; R_CONTRIBUTE=""
FROM_PREFLIGHT=0
AS_JSON=1

usage() { print_usage "$0"; }
# norm_bool VALUE -> true | false | unknown (anything not boolean-like).
norm_bool() {
  case "$(printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]')" in
    1|true|yes|on) printf 'true';;
    0|false|no|off) printf 'false';;
    *) printf 'unknown';;
  esac
}
# ready_arg FLAG VALUE -> the normalized value, warning when it is unparseable.
ready_arg() {
  local v; v="$(norm_bool "$2")"
  if [[ "$v" == "unknown" ]]; then
    log_warn "$1: unparseable readiness value '$2' (an unsubstituted placeholder?) — reading it from preflight instead."
  fi
  printf '%s' "$v"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --subject) SUBJECT="${2:-}"; shift 2;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --ready-analyze) R_ANALYZE="$(ready_arg "$1" "${2:-}")"; shift 2;;
    --ready-setup) R_SETUP="$(ready_arg "$1" "${2:-}")"; shift 2;;
    --ready-test) R_TEST="$(ready_arg "$1" "${2:-}")"; shift 2;;
    --ready-contribute) R_CONTRIBUTE="$(ready_arg "$1" "${2:-}")"; shift 2;;
    --from-preflight|--ready-from-preflight) FROM_PREFLIGHT=1; shift;;
    --json) AS_JSON=1; shift;;
    --human) AS_JSON=0; shift;;
    -h|--help) usage; exit 0;;
    *) log_warn "Unknown argument: $1"; shift;;
  esac
done

[[ -n "$SUBJECT" ]] || SUBJECT="$PWD"
# The router passes its first argument here, which is often a mode word
# (`/drupilot auto`) or the first word of a request (`/drupilot port this ...`)
# rather than a path. Fall back to the current directory, as the router's own
# state detection does, instead of failing the command load.
if [[ ! -d "$SUBJECT" ]]; then
  log_warn "'$SUBJECT' is not a directory; using the current directory as the subject."
  SUBJECT="$PWD"
fi
SUBJECT="$(cd "$SUBJECT" && pwd)"
TMAJ="$(subject_target_major "$SUBJECT")"

# --- Readiness ---------------------------------------------------------------
# Fill the values not given (or unparseable) from one preflight run when asked
# to, or when a caller passed garbage; whatever stays unknown defaults to true.
NEED_PF=0
for _r in "$R_ANALYZE" "$R_SETUP" "$R_TEST" "$R_CONTRIBUTE"; do
  [[ "$_r" == "unknown" ]] && NEED_PF=1
  [[ "$FROM_PREFLIGHT" == "1" && -z "$_r" ]] && NEED_PF=1
done
if [[ "$NEED_PF" == "1" ]]; then
  PF_READY=""
  if have_cmd jq; then
    PF_READY="$(bash "$(plugin_root)/scripts/env/preflight.sh" --profile all --json --quiet 2>/dev/null \
      | jq -r '.ready | [.analyze, .setup, .test, .contribute] | map(if . == null then "-" else tostring end) | join(" ")' 2>/dev/null || true)"
  else
    # No jq: preflight itself would report analyze as not ready (jq is a hard
    # analyze requirement), so say so rather than silently assuming readiness.
    PF_READY="false"
  fi
  if [[ -n "$PF_READY" ]]; then
    # Four space-separated tokens (true/false, or "-" when preflight omitted one).
    # shellcheck disable=SC2086  # intentional word split.
    set -- $PF_READY
    [[ -z "$R_ANALYZE"    || "$R_ANALYZE"    == "unknown" ]] && R_ANALYZE="$(norm_bool "${1:-}")"
    [[ -z "$R_SETUP"      || "$R_SETUP"      == "unknown" ]] && R_SETUP="$(norm_bool "${2:-}")"
    [[ -z "$R_TEST"       || "$R_TEST"       == "unknown" ]] && R_TEST="$(norm_bool "${3:-}")"
    [[ -z "$R_CONTRIBUTE" || "$R_CONTRIBUTE" == "unknown" ]] && R_CONTRIBUTE="$(norm_bool "${4:-}")"
  else
    log_warn "Could not read readiness from preflight; assuming the environment is ready."
  fi
fi
[[ -z "$R_ANALYZE"    || "$R_ANALYZE"    == "unknown" ]] && R_ANALYZE="true"
[[ -z "$R_SETUP"      || "$R_SETUP"      == "unknown" ]] && R_SETUP="true"
# test/contribute readiness is accepted (and filled) for CLI symmetry, but the
# ladder does not branch on it today.
[[ -z "$R_TEST"       || "$R_TEST"       == "unknown" ]] && R_TEST="true"
[[ -z "$R_CONTRIBUTE" || "$R_CONTRIBUTE" == "unknown" ]] && R_CONTRIBUTE="true"

# --- Gather state (read-only) ----------------------------------------------
ROOT="$(find_drupal_root "$SUBJECT" 2>/dev/null || true)"
# project_state_path, not project_state_dir: a read-only probe must not
# create a state dir for a directory it merely looked at.
STATE_DIR="$(project_state_path "$SUBJECT")"
IS_EXT="$(is_drupal_extension_dir "$SUBJECT" && echo true || echo false)"
TYPE="$(subject_type "$SUBJECT" 2>/dev/null || echo unknown)"

DDEV_CONFIGURED="false"; DDEV_RUNNING="false"
[[ -n "$ROOT" && -f "$ROOT/.ddev/config.yaml" ]] && DDEV_CONFIGURED="true"
ddev_running "$ROOT" 2>/dev/null && DDEV_RUNNING="true"

# Environment removed by /drupilot-clean (state.json .environment, cleared by
# the next ddev-up.sh / place-subject.sh), or a drupilot test-bed whose vendor/
# is gone: either way /drupilot-setup is what brings it back.
ENV_REMOVED="false"; ENV_LEVEL=""
if [[ "$(state_get "$SUBJECT" .environment.status "")" == "removed" ]]; then
  ENV_REMOVED="true"; ENV_LEVEL="$(state_get "$SUBJECT" .environment.level "")"
elif [[ -n "$ROOT" && -f "$ROOT/composer.json" && "$(testbed_kind "$ROOT")" != "none" ]]; then
  _vd="vendor"
  have_cmd jq && _vd="$(jq -r '.config["vendor-dir"] // "vendor"' "$ROOT/composer.json" 2>/dev/null || echo vendor)"
  [[ -f "$ROOT/${_vd:-vendor}/autoload.php" ]] || { ENV_REMOVED="true"; ENV_LEVEL="vendor"; }
fi

# A directory holding SEVERAL extensions (a monorepo's web/modules/custom, a
# folder of modules) is a set, not one subject: it is ported layer by layer
# with /drupilot-layers. Not an extension itself, not a Drupal root, and at
# least two *.info.yml at most four levels down (tests/, vendor/, contrib/,
# core/ and node_modules/ skipped, as layers.sh does). Cheap: names only.
EXT_COUNT=0
if [[ "$IS_EXT" == "false" && "$SUBJECT" != "$ROOT" && ! -f "$SUBJECT/composer.json" ]]; then
  EXT_COUNT="$(find "$SUBJECT" -maxdepth 4 \( -name tests -o -name vendor -o -name contrib \
      -o -name core -o -name node_modules -o -name '.*' ! -name . \) -prune -o \
      -type f -name '*.info.yml' -print 2>/dev/null | wc -l | tr -d ' ')"
  [[ "$EXT_COUNT" =~ ^[0-9]+$ ]] || EXT_COUNT=0
fi

ASSESSED="false"
{ [[ -f "$STATE_DIR/assess.json" ]] || phase_reached "$SUBJECT" assessed; } && ASSESSED="true"
EFFORT=""
have_cmd jq && EFFORT="$(jq -r '.verdict // .effort // empty' "$STATE_DIR/assess.json" 2>/dev/null || true)"
[[ -n "$EFFORT" ]] || EFFORT="$(state_get "$SUBJECT" .effort "")"
STATE_FILE="$(subject_state_file "$SUBJECT")"; [[ -f "$STATE_FILE" ]] || STATE_FILE=""

# Stages from state.json (recorded by port-report.sh / run-phpunit.sh through
# phase_record), falling back to the legacy <state_dir>/phase marker.
PHASE="$(phase_get "$SUBJECT")"
# A port finished before the stage was recorded still shows from its manifest.
[[ -n "$PHASE" ]] || PHASE="$(port_manifest_stage "$SUBJECT")"
PORTED="false"; phase_reached "$SUBJECT" ported && PORTED="true"
REFACTORED="false"; phase_reached "$SUBJECT" refactored && REFACTORED="true"

# Test outcome / preservation verdict from the persisted record.
TESTS="unknown"; PRESERVATION="unknown"; TESTS_FRESH="unknown"
if [[ -f "$STATE_DIR/last-test.json" ]] && have_cmd jq; then
  TESTS="$(jq -r '.status // "unknown"' "$STATE_DIR/last-test.json" 2>/dev/null || echo unknown)"
  PRESERVATION="$(jq -r '.preservation // "unknown"' "$STATE_DIR/last-test.json" 2>/dev/null || echo unknown)"
  # A green run recorded on other sources (or by drupilot 0.9, whose digest is
  # of another algorithm) is no current proof: the suite runs again.
  TESTS_FRESH="$(digest_freshness "$SUBJECT" "$STATE_DIR/last-test.json")"
fi

# The open blocking core removals of the worklist (a hard break, or a
# dependency no release covers) whose file is still as it was found: the same
# items that make port-summary.sh say "blocked".
REMOVALS_OPEN=""
if [[ "$PORTED" == "true" ]] && have_cmd jq; then
  REMOVALS_OPEN="$(removal_items "$SUBJECT" 2>/dev/null | jq -r '[.[] | select(.blocking and .fresh) | "\(.file) (\(.reason))"] | unique | join(", ")' 2>/dev/null || true)"
fi

# Did the developer opt into the Phase 2 refactor? (pref / env, default false.)
WANT_REFACTOR="$(config_get DRUPILOT_WANT_REFACTOR false)"; WANT_REFACTOR="$(norm_bool "$WANT_REFACTOR")"
[[ "$WANT_REFACTOR" == "true" ]] || WANT_REFACTOR="false"

# --- The ladder ------------------------------------------------------------
NEXT=""; CMD=""; REASON=""
if [[ "$R_ANALYZE" == "false" ]]; then
  NEXT="doctor"; CMD="/drupilot-doctor"
  REASON="The analysis requirements are not met yet — fix them first."
elif [[ "$EXT_COUNT" -ge 2 ]]; then
  NEXT="layers"; CMD="/drupilot-layers $SUBJECT plan"
  REASON="This directory holds $EXT_COUNT extensions, not one: plan the porting order layer by layer (dependencies first), then port each layer."
elif [[ "$R_SETUP" == "true" && "$ENV_REMOVED" == "true" ]]; then
  NEXT="setup"; CMD="/drupilot-setup"
  REASON="The environment was removed (${ENV_LEVEL:-clean}) — re-run setup to rebuild it: vendor/ comes back from composer.lock, the core version from the lockfile."
elif [[ "$R_SETUP" == "true" && "$DDEV_CONFIGURED" == "false" ]]; then
  NEXT="setup"; CMD="/drupilot-setup"
  REASON="No DDEV environment yet — provision Drupal $TMAJ + the toolchain so the port and tests can run."
elif [[ "$ASSESSED" == "false" ]]; then
  NEXT="assess"; CMD="/drupilot-assess"
  REASON="Not assessed yet — measure the effort and get a phased plan before touching code."
elif [[ "$PORTED" == "false" ]]; then
  NEXT="port"; CMD="/drupilot-port"
  REASON="Assessed but not ported — apply the minimal Drupal $TMAJ compatibility port."
elif [[ "$WANT_REFACTOR" == "true" && "$REFACTORED" == "false" ]]; then
  NEXT="refactor"; CMD="/drupilot-refactor"
  REASON="Ported, and you opted into the full Drupal $TMAJ way — run the refactor (opt-in)."
elif [[ -n "$REMOVALS_OPEN" ]]; then
  # Tests cannot settle it (often they cannot even install the extension),
  # and a port that is blocked is not ready to contribute.
  NEXT="port"; CMD="/drupilot-port"
  REASON="The port is blocked by something Drupal $TMAJ no longer has: $REMOVALS_OPEN. Settle it before running the tests or contributing."
elif [[ "$TESTS" == "failed" && "$PRESERVATION" == "not-verified-unbaselined" ]]; then
  NEXT="test"; CMD="/drupilot-test"
  REASON="The last run is red on tests the pre-port baseline never meaningfully ran (their group crashed, or the un-ported module could not be installed) — they may be regressions: fix them in the code (never the test)."
elif [[ "$TESTS" == "failed" && "$PRESERVATION" == "pre-existing-failures" ]]; then
  NEXT="test"; CMD="/drupilot-test"
  REASON="The last run is red only on failures that already failed before the port (no regression against the baseline) — they prove nothing either way: fix them in the code or document them, and review any that now fail differently."
elif [[ "$TESTS" == "failed" ]]; then
  NEXT="test"; CMD="/drupilot-test"
  REASON="The last test run was red — fix the code (never the test) until the suite is green."
elif [[ "$TESTS" == "unknown" ]]; then
  NEXT="test"; CMD="/drupilot-test"
  REASON="Ported but the suite has not been run on Drupal $TMAJ yet — run it to confirm behavior is preserved."
elif [[ "$TESTS_FRESH" == "false "* ]]; then
  NEXT="test"; CMD="/drupilot-test"
  if [[ "$TESTS_FRESH" == "false digest-algorithm" ]]; then
    REASON="The last test run was recorded by an older drupilot, which cannot tell whether the code changed since — run the suite again to confirm behavior is preserved."
  else
    REASON="The code changed since the last test run — run the suite again to confirm behavior is preserved."
  fi
else
  # Tests ran (passed / none-run). Be honest about the preservation verdict: a
  # 'none-run' (no tests) or 'blocked' result is NOT green, so never call it that.
  case "$PRESERVATION" in
    not-verified-no-tests)
      STATE_NOTE="Ported, but the subject ships no tests, so preservation is NOT verified (drupilot does not fabricate them). Adding tests is recommended before relying on it.";;
    not-verified-blocked)
      STATE_NOTE="Ported, but the tests could not run (an external blocker), so preservation is NOT verified — see the documented blocker.";;
    verified-partial)
      STATE_NOTE="Ported; the tests that ran are green, but some groups were skipped (an external blocker), so preservation is only PARTIALLY verified.";;
    *)
      STATE_NOTE="Ported and green — behavior preservation is verified.";;
  esac
  # An extension tracked by the repository of the Drupal root that holds it is
  # the site's own code: there is nothing to contribute upstream.
  SITE_OWN="false"
  if [[ "$IS_EXT" == "true" && -n "$ROOT" && "$ROOT" != "$SUBJECT" ]]; then
    _top="$(git -C "$SUBJECT" rev-parse --show-toplevel 2>/dev/null || true)"
    if [[ -n "$_top" ]]; then
      case "$(cd "$ROOT" && pwd -P)/" in "$(cd "$_top" && pwd -P)"/*) SITE_OWN="true";; esac
    fi
  fi
  if [[ "$SITE_OWN" == "true" ]]; then
    NEXT="done"; CMD=""
    REASON="$STATE_NOTE It is this site's own code: review the diff and commit it in the site's repository."
  elif [[ "$IS_EXT" == "true" ]]; then
    NEXT="contribute"; CMD="/drupilot-contribute"
    REASON="$STATE_NOTE Contributing upstream is opt-in — or get a patch any time with /drupilot-patch."
  else
    NEXT="done"; CMD=""
    REASON="$STATE_NOTE Nothing required next; /drupilot-patch can produce a patch any time."
  fi
fi

# --- Emit ------------------------------------------------------------------
if [[ "$AS_JSON" == "1" ]] && have_cmd jq; then
  jq -n \
    --arg next "$NEXT" --arg command "$CMD" --arg reason "$REASON" \
    --arg phase "$PHASE" --argjson assessed "$ASSESSED" --arg effort "$EFFORT" --arg state_file "$STATE_FILE" \
    --argjson ddev_configured "$DDEV_CONFIGURED" --argjson ddev_running "$DDEV_RUNNING" \
    --arg tests "$TESTS" --arg preservation "$PRESERVATION" \
    --argjson is_extension "$IS_EXT" --arg type "$TYPE" --argjson env_removed "$ENV_REMOVED" \
    '{next:$next, command:$command, reason:$reason,
      phase: ($phase | select(. != "") // null),
      assessed:$assessed, effort: ($effort | select(. != "") // null),
      ddev_configured:$ddev_configured, ddev_running:$ddev_running,
      tests:$tests, preservation:$preservation, is_extension:$is_extension, type:$type,
      state_file: ($state_file | select(. != "") // null), environment_removed: $env_removed}'
else
  if [[ -n "$CMD" ]]; then printf 'Next: %s — %s\n' "$CMD" "$REASON"
  else printf 'Next: (nothing required) — %s\n' "$REASON"; fi
fi
exit 0
