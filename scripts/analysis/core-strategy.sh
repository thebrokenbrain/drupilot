#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/analysis/core-strategy.sh
# Recommend the Drupal core compatibility target for a module/theme port to the
# target major T (subject_target_major): whether to declare
# `core_version_requirement: ^11` (T only) or `^10 || ^11` (keep the previous
# major; the ranges are config/targets/<T>.json default_ranges), the composer `drupal/core` constraint, the
# composer `require.php` that choice implies, and the SemVer version bump it
# warrants — with a human-readable rationale.
#
# Policy (see config _core_target_comment): a Drupal 11 port's PHP floor is the
# resolved DRUPILOT_PHP_TARGET (>= 8.3). Because Drupal 10 itself allows PHP 8.1,
# keeping D10 ALWAYS declares `require.php: ">=<target>"` so a D10 + PHP<target
# site is blocked at install (composer) instead of fataling at runtime. `^11`
# alone needs no require.php (core enforces its own minimum).
#
# Decision: DRUPILOT_CORE_TARGET_STRATEGY (auto|d11-only|keep-d10), with the
# legacy DRUPILOT_KEEP_D10 boolean honored as an override. `auto` keeps the
# widest BC-preserving set and switches to ^11 on a BC break / Phase 2 refactor.
#
# Usage:
#   core-strategy.sh --subject DIR [--phase port|refactor]
#                    [--bc-break|--no-bc-break] [--json] [-h|--help]
#
# Options:
#   --subject DIR   Module/theme directory (default: current directory).
#   --phase P       port (default) or refactor. `refactor` implies a BC break.
#   --bc-break      Assert a public-API BC break (forces ^11 + major).
#   --no-bc-break   Assert there is no BC break (overrides the phase default).
#   --json          Print only the JSON payload (suppress the human table).
#   -h, --help      Show this help.
#
# Read-only and ungated: it only reads the subject's *.info.yml and config.
# Output: a human table on STDERR; the recommendation JSON on STDOUT.
# =============================================================================
set -euo pipefail

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SUBJECT=""
PHASE="port"
BC_OVERRIDE="auto"
JSON_ONLY=0

usage() { print_usage "$0"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --subject) SUBJECT="${2:-}"; shift 2;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --phase) PHASE="${2:-}"; shift 2;;
    --phase=*) PHASE="${1#*=}"; shift;;
    --bc-break) BC_OVERRIDE="yes"; shift;;
    --no-bc-break) BC_OVERRIDE="no"; shift;;
    --json) JSON_ONLY=1; shift;;
    -h|--help) usage; exit 0;;
    *) log_warn "Unknown argument: $1"; shift;;
  esac
done

# Resolve the subject directory (default cwd).
SUBJECT="${SUBJECT:-$PWD}"
SUBJECT_ABS="$(cd "$SUBJECT" 2>/dev/null && pwd || true)"
[[ -n "$SUBJECT_ABS" && -d "$SUBJECT_ABS" ]] || die "Subject directory not found: '$SUBJECT'." 1

case "$PHASE" in
  port|refactor) : ;;
  *) die "Invalid --phase '$PHASE' (expected port|refactor)." 1;;
esac

have_cmd jq || die "jq is required for core-strategy.sh." 1
TMAJ="$(subject_target_major "$SUBJECT_ABS")"
PMAJ=$((TMAJ - 1))

if ! is_drupal_extension_dir "$SUBJECT_ABS"; then
  log_warn "No *.info.yml in '$SUBJECT_ABS' — treating current core_version_requirement as unknown."
fi

# --- Derive the code-based PHP floor (used only when keeping Drupal 10) -----
# Cheap, read-only heuristic scan; skipped when the conservative 'target'
# strategy is selected or the caller already provided a floor.
FLOOR_STRATEGY="$(config_get DRUPILOT_REQUIRE_PHP_FLOOR detect)"
if [[ "$(lc "$FLOOR_STRATEGY")" == "detect" && -z "${DRUPILOT_DETECTED_PHP_FLOOR:-}" ]]; then
  DETECT_SCRIPT="$(plugin_root)/scripts/analysis/detect-php-floor.sh"
  if [[ -r "$DETECT_SCRIPT" ]]; then
    DF_JSON="$(bash "$DETECT_SCRIPT" --subject "$SUBJECT_ABS" --json 2>/dev/null || true)"
    DF="$(printf '%s' "$DF_JSON" | jq -r '.floor // empty' 2>/dev/null || true)"
    DF_SIGNALS="$(printf '%s' "$DF_JSON" | jq -r '.signals | length' 2>/dev/null || true)"
    [[ -n "$DF" ]] && export DRUPILOT_DETECTED_PHP_FLOOR="$DF"
  fi
fi

# --- Compute the recommendation (JSON on stdout from the helper) -----------
JSON="$(recommend_core_target "$SUBJECT_ABS" "$PHASE" "$BC_OVERRIDE" "$TMAJ")"
# The floor of the recommended range (ADR 0029): a function every core of it
# provides through a polyfill does not raise the floor, as in the upgrade
# plan. When that lowers the floor this script detected, recompute once (a
# scan with no signal has nothing a polyfill could lower).
if [[ -n "${DF:-}" && "${DF_SIGNALS:-0}" != "0" && -r "${DETECT_SCRIPT:-}" ]]; then
  REC_REQ="$(printf '%s' "$JSON" | jq -r '.recommended_core_version_requirement // empty' 2>/dev/null || true)"
  if [[ -n "$REC_REQ" ]]; then
    DF2="$(bash "$DETECT_SCRIPT" --subject "$SUBJECT_ABS" --range "$REC_REQ" --json 2>/dev/null | jq -r '.floor // empty' 2>/dev/null || true)"
    if [[ -n "$DF2" && "$DF2" != "$DF" ]]; then
      export DRUPILOT_DETECTED_PHP_FLOOR="$DF2"
      JSON="$(recommend_core_target "$SUBJECT_ABS" "$PHASE" "$BC_OVERRIDE" "$TMAJ")"
    fi
  fi
fi

# --- Human table (stderr) unless --json ------------------------------------
if [[ "$JSON_ONLY" -eq 0 ]]; then
  MACHINE="$(subject_machine_name "$SUBJECT_ABS" 2>/dev/null || echo '?')"
  get() { printf '%s' "$JSON" | jq -r "$1 // \"-\""; }

  log_step "Core compatibility target — $MACHINE (phase: $PHASE)"
  log_plain "  Current core_version_requirement : $(get '.current_core_version_requirement')"
  log_plain "  Strategy                         : $(get '.strategy')"
  log_plain "  Recommended core_version_req     : $(get '.recommended_core_version_requirement')"
  log_plain "  composer drupal/core constraint  : $(get '.composer_core_constraint')"
  log_plain "  composer require.php             : $(get '.require_php')"
  log_plain "  PHP target (policy floor)        : $(get '.php_target')"
  log_plain "  PHP floor (detected/effective)   : $(get '.php_floor_detected') / $(get '.php_floor_effective')"
  # Render the boolean explicitly: jq's `//` treats false as empty, so `get`
  # would hide the all-important `false` as "-".
  TCOMPAT="$(printf '%s' "$JSON" | jq -r '.php_floor_target_compatible | if . == null then "- (no constructs scanned)" elif . then "yes" else "NO — uses constructs newer than the target" end')"
  log_plain "  Compatible with PHP target       : $TCOMPAT"
  log_plain "  Drupal $PMAJ support                : $(get '.d10_support')"
  log_plain "  Core legs to verify              : $(printf '%s' "$JSON" | jq -r '(.verify_cores // []) | if length == 0 then "-" else join(", ") end')"
  log_plain "  Version bump (SemVer)            : $(get '.version_bump')"

  log_plain ""
  log_plain "  Rationale:"
  printf '%s' "$JSON" | jq -r '.rationale[] | "    - " + .' >&2 || true

  SUGG_COUNT="$(printf '%s' "$JSON" | jq -r '.suggested_remaining_tasks | length')"
  if [[ "$SUGG_COUNT" != "0" ]]; then
    log_plain ""
    log_plain "  Suggested remaining tasks (for the issue / before release):"
    printf '%s' "$JSON" | jq -r '.suggested_remaining_tasks[] | "    + " + .' >&2 || true
  fi

  WARN_COUNT="$(printf '%s' "$JSON" | jq -r '.warnings | length')"
  if [[ "$WARN_COUNT" != "0" ]]; then
    log_plain ""
    log_plain "  Warnings:"
    printf '%s' "$JSON" | jq -r '.warnings[] | "    ! " + .' >&2 || true
  fi
  hr
fi

# --- Machine-readable payload (stdout) -------------------------------------
printf '%s\n' "$JSON"
exit 0
