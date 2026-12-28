#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/env/install-toolchain.sh
# Install the Composer dev toolchain into a Drupal 11 DDEV project, pinned
# deterministically, then PROVE it works (a smoke test) and freeze it in the
# lock. Replaces the hand-written `ddev composer require --dev ...` of setup.
#
# Packages (config/defaults.json .packages): palantirnet/drupal-rector,
# rector/rector, phpstan/phpstan, phpstan/extension-installer,
# mglaman/phpstan-drupal, phpstan/phpstan-deprecation-rules, drupal/coder
# (DRUPILOT_CODER_CONSTRAINT), drupal/core-dev (matched to the installed core
# via core_dev_requirement) and, with --with-upgrade-status, drupal/upgrade_status.
# Drush is NOT installed here (ddev-up.sh owns it, as a regular require).
#
# Lenient dependencies (DRUPILOT_LENIENT_DEPS, default off; AR-08, AR-28): a
# comma-separated list of drupal/<project> packages lets those contrib
# dependencies install on the test-bed although their drupal/core constraint
# does not admit its core yet. It installs mglaman/composer-drupal-lenient
# (.packages.lenient) and adds them to the bed's composer.json
# extra.drupal-lenient.allowed-list, on a test-bed drupilot built only (never
# your own project, never production; a warning skips it there). The list in
# effect is lenient_packages: the lock keeps it as .lenient_packages and every
# test record (last-test.json) as lenient[]. It is never a preservation value:
# a green suite with a lenient dependency does not show the dependency
# supports the core.
#
# The known-good reference is a matrix (config/toolchain-reference.json): one
# cell per Drupal major family. The test-bed's cell is the one its lock records
# (toolchain_cell), else the one config/targets/<major>.json names for the
# installed core's major; a lock drupilot 0.9 wrote (it pins rector/rector and
# records no cell) is cell legacy_v1, 0.9's own set, until it is refreshed
# (--source reference), and a notice says so. A cell that is not verified yet
# pins nothing: its packages resolve from the ranges, with a warning. A lock
# recorded for another cell (a Drupal 11 lock on a root now on Drupal 12) is
# not this cell's set: none of its pins is used.
#
# Where each version comes from (--source, default DRUPILOT_TOOLCHAIN_SOURCE=auto):
#   auto       Deterministic mode (DRUPILOT_DETERMINISTIC, default true):
#                - the project lock, when it pins EVERY package of the
#                  cell's known-good set (a complete, previously working set)
#                  and records no other cell;
#                - otherwise the cell's set as a whole (a partial lock is never
#                  mixed with the reference: that combination was never
#                  tested);
#                - packages the reference does not pin: lock, else the range.
#              Non-deterministic mode: the .packages ranges (fresh resolve).
#   reference  The set of the installed core's cell, ignoring the lock (the
#              repair path after a broken resolve, and the refresh of a 0.9
#              lock); the lock is then refreshed from what got installed and
#              records the cell.
#   range      The .packages ranges only (fresh resolve).
# Security advisories: Composer 2.9 and later refuses a version that has one, and
# one on a package drupal/core-recommended pins stops every require. On a
# test-bed drupilot built that check is turned off (testbed_allow_advisories);
# on your own site it stays on, and the failure says what to do.
#
# If Composer cannot resolve the pinned set against this project (e.g. a newer
# core needs a newer PHPStan), it retries once with the ranges and says so.
# drupal/coder's range is DRUPILOT_CODER_CONSTRAINT when set, else the
# major.minor of the cell's own coder pin (drupal/core-dev 12 requires coder 9),
# else the config default.
# --with-upgrade-status is skipped, with a note, on a cell that pins drush to
# null: upgrade_status needs drush to analyse anything (Drupal 12, ADR 0004).
#
# After installing it runs the smoke test (rector_smoke in common.sh: a Rector
# dry-run of a trivial file with the Drupal 10 set, plus `phpstan --version`) and
# re-syncs the lock (lock-sync.sh) so the exact installed toolchain is frozen.
# Idempotent: when every pinned package is already installed at its exact
# version, Composer is not run at all.
#
# On your own site (a root drupilot did not build: testbed_kind none), the
# site's require-dev and allow-plugins are kept first, once, in the root's
# state dir (toolchain-origin.json), so scripts/env/remove-toolchain.sh can
# take the toolchain out again when the port is done.
#
# Usage:
#   install-toolchain.sh [--subject DIR | --dir ROOT] [--source auto|reference|range]
#                        [--with-upgrade-status] [--no-core-dev] [--smoke-only]
#                        [--dry-run] [--json] [-h|--help]
#
# Options:
#   --subject DIR          A module/theme path; the Drupal root is derived from it.
#   --dir ROOT             The Drupal project root (composer.json + .ddev/).
#   --source S             Version source (see above). Default: auto.
#   --with-upgrade-status  Also install drupal/upgrade_status (not where the
#                          cell has no drush).
#   --no-core-dev          Skip drupal/core-dev (PHPUnit + test deps).
#   --smoke-only           Do not install; only run the smoke test (+ diagnostics).
#   --dry-run              Print the resolved package specs; run nothing.
#   --json                 JSON summary on STDOUT:
#                          {ok, status, root, source, deterministic, cell,
#                           packages: [{name, spec, source, installed}], composer_ran,
#                           fallback_to_ranges, smoke:{ok, error}, lock_synced,
#                           lenient: [packages]} (lenient: the list asked for on
#                           a dry-run, else the one in effect on the bed)
#                          status: installed | unchanged | dry-run | smoke-only |
#                                  smoke-failed | composer-failed
#   -h, --help             Show this help.
#
# Gate: the `setup` profile (Docker + daemon + DDEV) and a running DDEV project
# (not needed for --dry-run).
# Exit codes: 0 ok · 1 usage error or Composer failure · 2 gate (requirements
# missing, no Drupal root, DDEV not running) · 3 the toolchain is installed but
# BROKEN (smoke test failed — the diagnostic names the known-good versions).
# =============================================================================
set -euo pipefail

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SUBJECT=""
ROOT=""
SOURCE=""
WITH_US=0
WITH_CORE_DEV=1
SMOKE_ONLY=0
DRY=0
AS_JSON=0

usage() { print_usage "$0"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --subject) SUBJECT="${2:-}"; shift 2;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --dir|--root) ROOT="${2:-}"; shift 2;;
    --dir=*|--root=*) ROOT="${1#*=}"; shift;;
    --source) SOURCE="${2:-}"; shift 2;;
    --source=*) SOURCE="${1#*=}"; shift;;
    --with-upgrade-status) WITH_US=1; shift;;
    --no-core-dev) WITH_CORE_DEV=0; shift;;
    --smoke-only) SMOKE_ONLY=1; shift;;
    --dry-run) DRY=1; shift;;
    --json) AS_JSON=1; shift;;
    -h|--help) usage; exit 0;;
    *) log_err "Unknown argument: $1"; usage >&2; exit 1;;
  esac
done

for _v in "$SUBJECT" "$ROOT"; do
  case "$_v" in \<*\>|*\<*\>*) die "Got the unsubstituted placeholder '$_v' — pass the real path." 1;; esac
done
[[ -n "$SOURCE" ]] || SOURCE="$(config_get DRUPILOT_TOOLCHAIN_SOURCE auto)"
SOURCE="$(lc "$SOURCE")"
case "$SOURCE" in auto|reference|range) ;; *) die "Invalid --source '$SOURCE' (expected auto, reference or range)." 1;; esac
have_cmd jq || die "jq is required (run /drupilot-doctor)." 2

# --- Resolve the Drupal root ------------------------------------------------
# A --subject resolves to the root it is ported in (subject_project_root): never
# a project checkout without installed core, e.g. a monorepo with a committed
# .ddev/, whose composer.json belongs to the user.
if [[ -z "$ROOT" && -n "$SUBJECT" ]]; then
  ROOT="$(subject_project_root "$SUBJECT")"
elif [[ -z "$ROOT" ]]; then
  ROOT="$(drupal_run_root "$PWD" 2>/dev/null || true)"
fi
[[ -n "$ROOT" && -d "$ROOT" ]] || die "Could not locate the Drupal root (pass --dir ROOT, or run ddev-up.sh first)." 2
ROOT="$(cd "$ROOT" && pwd)"
[[ -f "$ROOT/composer.json" ]] || die "No composer.json at $ROOT — run ddev-up.sh first." 2
export DRUPILOT_PROJECT_DIR="$ROOT"
REF_FILE="$(toolchain_reference_file)"

# --- Lenient dependencies (bed only) -------------------------------------------
LENIENT=()
LENIENT_REQ="$(config_get DRUPILOT_LENIENT_DEPS off)"
case "$(lc "$LENIENT_REQ")" in
  ""|off|false|no|0) ;;
  *)
    IFS=',' read -r -a _lp <<< "$LENIENT_REQ"
    for _p in ${_lp[@]+"${_lp[@]}"}; do
      _p="$(printf '%s' "$_p" | tr -d '[:space:]')"
      [[ -n "$_p" ]] || continue
      [[ "$_p" =~ ^drupal/[a-z0-9_]+$ ]] \
        || die "DRUPILOT_LENIENT_DEPS: '$_p' is not a drupal/<project> package (expected off, or a comma-separated list such as drupal/token,drupal/ctools)." 1
      LENIENT+=("$_p")
    done
    if [[ ${#LENIENT[@]} -gt 0 && "$(testbed_kind "$ROOT")" == "none" ]]; then
      log_warn "DRUPILOT_LENIENT_DEPS applies only to a test-bed drupilot built; $ROOT is your own project, whose composer.json drupilot never makes lenient. Skipped."
      LENIENT=()
    fi;;
esac
LENIENT_JSON="$(jq -c -n '$ARGS.positional | unique' --args ${LENIENT[@]+"${LENIENT[@]}"})"

DETERMINISTIC=true; deterministic_mode || DETERMINISTIC=false
# The toolchain cell: the lock's (a 0.9 lock: legacy_v1) when the lock decides
# (auto, deterministic), else the cell of the installed core's major.
if [[ "$SOURCE" == "auto" && "$DETERMINISTIC" == "true" ]]; then CELL="$(toolchain_cell_for "$ROOT")"
else CELL="$(toolchain_cell_for "$ROOT" fresh)"; fi
log_step "drupilot toolchain"
log_info "Drupal root   : $ROOT"
log_info "Version source: $SOURCE (deterministic: $DETERMINISTIC)"
log_info "Toolchain cell: $CELL"
if [[ "$CELL" == "legacy_v1" ]]; then
  log_warn "This project's lock was written by drupilot 0.9: it keeps 0.9's toolchain (legacy_v1) until you refresh it to cell $(toolchain_cell_for "$ROOT" fresh):"
  log_warn "  bash \"$(plugin_root)/scripts/env/install-toolchain.sh\" --dir \"$ROOT\" --source reference"
elif [[ "$SOURCE" != "range" ]] && ! toolchain_cell_verified "$CELL"; then
  log_warn "Toolchain cell $CELL has no verified set yet: its packages come from the project lock when it pins them, else from the config/defaults.json ranges."
fi

# --- Gate (not for a dry run) -----------------------------------------------
if [[ "$DRY" != "1" ]]; then
  if ! bash "$(plugin_root)/scripts/env/preflight.sh" --profile setup --quiet >/dev/null 2>&1; then
    log_err "The 'setup' requirements are not satisfied; cannot install the toolchain."
    bash "$(plugin_root)/scripts/env/preflight.sh" --profile setup >&2 || true
    exit 2
  fi
  ddev_ensure_running "$ROOT" \
    || die "The DDEV project at $ROOT is not running and could not be started (run ddev-up.sh, or 'ddev start')." 2
  ddev_running "$ROOT" || die "The DDEV project at $ROOT is not running (run ddev-up.sh, or 'ddev start')." 2
fi

# --- Build the package list --------------------------------------------------
# Parallel arrays (bash 3.2: no associative arrays): name, range spec.
PKG_NAMES=()
PKG_RANGES=()
add_pkg() {   # add_pkg <config .packages key> [constraint override]
  local spec name range
  spec="$(config_json ".packages.$1" "")"
  [[ -n "$spec" ]] || return 0
  name="${spec%%:*}"
  range=""; [[ "$spec" == *:* ]] && range="${spec#*:}"
  [[ -n "${2:-}" ]] && range="$2"
  PKG_NAMES+=("$name"); PKG_RANGES+=("$range")
  return 0
}
add_pkg drupal_rector
add_pkg rector
add_pkg phpstan
add_pkg phpstan_extension_installer
add_pkg phpstan_drupal
add_pkg phpstan_deprecation_rules
CODER_RANGE="$(config_get_explicit DRUPILOT_CODER_CONSTRAINT)"
if [[ -z "$CODER_RANGE" ]]; then
  _cp="$(toolchain_reference_version drupal/coder "$CELL")"
  [[ "$_cp" =~ ^([0-9]+)\.([0-9]+)\. ]] && CODER_RANGE="^${BASH_REMATCH[1]}.${BASH_REMATCH[2]}"
fi
[[ -n "$CODER_RANGE" ]] || CODER_RANGE="$(config_get DRUPILOT_CODER_CONSTRAINT "^8.3")"
add_pkg coder "$CODER_RANGE"
if [[ "$WITH_US" == "1" ]] && toolchain_cell_without_drush "$CELL"; then
  log_warn "Not installing drupal/upgrade_status: no drush release installs here (toolchain cell $CELL), and upgrade_status needs drush to analyse anything."
  WITH_US=0
fi
[[ "$WITH_US" == "1" ]] && add_pkg upgrade_status
[[ ${#LENIENT[@]} -gt 0 ]] && add_pkg lenient
if [[ "$WITH_CORE_DEV" == "1" ]]; then
  # drupal/core-dev, or the cell's test packages one by one (Drupal 10).
  for _cd in $(core_dev_requirement "$ROOT"); do
    PKG_NAMES+=("${_cd%%:*}"); PKG_RANGES+=("${_cd#*:}")
  done
fi

# A lock recorded for another cell (toolchain_cell_for gave way to the core's
# cell) is not a set that worked here: none of its pins is used. Only auto in
# deterministic mode reads the lock's pins.
LOCK_USABLE=1
_lc="$(toolchain_lock_cell "$ROOT")"
if [[ "$SOURCE" == "auto" && "$DETERMINISTIC" == "true" && -n "$_lc" && "$_lc" != "$CELL" ]]; then
  LOCK_USABLE=0
  if [[ "$_lc" == "legacy_v1" ]]; then
    log_info "The project lock holds drupilot 0.9's toolchain, not toolchain cell $CELL's: its pins are not used."
  else
    log_info "The project lock was written for toolchain cell $_lc, not $CELL: its pins are not used."
  fi
fi
# Is the lock a COMPLETE known-good set (every reference-pinned package we
# install is in the lock)? Only then is it preferred over the reference.
lock_complete="$LOCK_USABLE"
for i in "${!PKG_NAMES[@]}"; do
  n="${PKG_NAMES[$i]}"
  [[ "$lock_complete" == "1" ]] || break
  [[ -n "$(toolchain_reference_version "$n" "$CELL")" ]] || continue
  [[ -n "$(lock_get ".toolchain.\"$n\"" "")" ]] || { lock_complete=0; break; }
done

# spec_for <index> <mode:pinned|range> -> "<spec>\t<source>"
spec_for() {
  local i="$1" mode="$2" n r lockv refv
  n="${PKG_NAMES[$i]}"; r="${PKG_RANGES[$i]}"
  lockv=""; [[ "$LOCK_USABLE" == "1" ]] && lockv="$(lock_get ".toolchain.\"$n\"" "")"
  refv="$(toolchain_reference_version "$n" "$CELL")"
  if [[ "$mode" == "pinned" ]]; then
    case "$SOURCE" in
      reference)
        if [[ -n "$refv" ]]; then printf '%s:%s\treference' "$n" "$refv"; return 0; fi;;
      auto)
        if [[ "$DETERMINISTIC" == "true" ]]; then
          if [[ -n "$refv" ]]; then
            if [[ "$lock_complete" == "1" && -n "$lockv" ]]; then printf '%s:%s\tlock' "$n" "$lockv"; return 0; fi
            printf '%s:%s\treference' "$n" "$refv"; return 0
          fi
          if [[ -n "$lockv" ]]; then printf '%s:%s\tlock' "$n" "$lockv"; return 0; fi
        fi;;
    esac
  fi
  if [[ -n "$r" ]]; then printf '%s:%s\trange' "$n" "$r"; else printf '%s\trange' "$n"; fi
  return 0
}

TAB=$'\t'
SPECS=(); SRCS=()
build_specs() {   # build_specs <pinned|range>
  local i line
  SPECS=(); SRCS=()
  for i in "${!PKG_NAMES[@]}"; do
    line="$(spec_for "$i" "$1")"
    SPECS+=("${line%%"$TAB"*}"); SRCS+=("${line#*"$TAB"}")
  done
  return 0
}
build_specs pinned

# Effective source label for the summary.
EFFECTIVE_SOURCE="range"
for s in "${SRCS[@]}"; do
  case "$s" in reference) EFFECTIVE_SOURCE="reference"; break;; lock) EFFECTIVE_SOURCE="lock";; esac
done

show_specs() {
  local i
  for i in "${!SPECS[@]}"; do log_plain "   $(printf '%-44s' "${SPECS[$i]}") (${SRCS[$i]})"; done
  return 0
}

# all_exact_installed -> 0 when every spec is an exact version already installed.
all_exact_installed() {
  local i spec n v inst
  for i in "${!SPECS[@]}"; do
    spec="${SPECS[$i]}"; n="${spec%%:*}"
    [[ "$spec" == *:* ]] || return 1
    v="${spec#*:}"
    [[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 1
    inst="$(installed_package_version "$ROOT" "$n")"
    [[ "$inst" == "$v" ]] || return 1
  done
  return 0
}

COMPOSER_RAN=false
FALLBACK=false
STATUS=""
SMOKE_OK=null
SMOKE_ERR=""
LOCK_SYNCED=false

emit_json() {
  [[ "$AS_JSON" == "1" ]] || return 0
  local pk="[]" i n
  if [[ ${#SPECS[@]} -gt 0 ]]; then
    pk="$(for i in "${!SPECS[@]}"; do
            n="${SPECS[$i]%%:*}"
            jq -nc --arg name "$n" --arg spec "${SPECS[$i]}" --arg src "${SRCS[$i]}" \
                   --arg inst "$(installed_package_version "$ROOT" "$n")" \
              '{name:$name, spec:$spec, source:$src, installed:(if $inst=="" then null else $inst end)}'
          done | jq -sc .)"
  fi
  jq -n --arg status "$STATUS" --arg root "$ROOT" --arg source "$EFFECTIVE_SOURCE" \
        --arg requested "$SOURCE" --argjson det "$DETERMINISTIC" --argjson packages "$pk" \
        --argjson composer_ran "$COMPOSER_RAN" --argjson fallback "$FALLBACK" \
        --argjson smoke_ok "$SMOKE_OK" --arg smoke_err "$SMOKE_ERR" \
        --argjson lock_synced "$LOCK_SYNCED" --arg reference "$REF_FILE" --arg cell "$CELL" \
        --argjson lenient "$(if [[ "$STATUS" == "dry-run" ]]; then printf '%s' "$LENIENT_JSON"; else lenient_packages "$ROOT"; fi)" \
    '{ok: (($status|IN("installed","unchanged","dry-run","smoke-only")) and ($smoke_ok != false)),
      status:$status, root:$root, source:$source, requested_source:$requested,
      deterministic:$det, reference:$reference, cell:$cell, packages:$packages,
      composer_ran:$composer_ran, fallback_to_ranges:$fallback,
      smoke:{ok:$smoke_ok, error:(if $smoke_err=="" then null else $smoke_err end)},
      lock_synced:$lock_synced, lenient:$lenient}'
  return 0
}

run_smoke() {
  log_step "Smoke test: Rector dry-run (Drupal 10 set) + phpstan --version"
  local out
  if out="$(rector_smoke "$ROOT")"; then
    SMOKE_OK=true
    log_ok "Toolchain smoke test passed."
    return 0
  fi
  SMOKE_OK=false; SMOKE_ERR="$out"
  log_err "Toolchain smoke test FAILED — the installed toolchain is broken:"
  printf '%s\n' "$out" | sed 's/^/     /' >&2
  toolchain_diagnostics "$ROOT" "$CELL"
  return 1
}

# --- Smoke only ---------------------------------------------------------------
if [[ "$SMOKE_ONLY" == "1" ]]; then
  SPECS=(); SRCS=(); EFFECTIVE_SOURCE="none"
  if run_smoke; then STATUS="smoke-only"; emit_json; exit 0; fi
  STATUS="smoke-failed"; emit_json; exit 3
fi

log_info "Packages:"
show_specs

# --- Dry run --------------------------------------------------------------------
if [[ "$DRY" == "1" ]]; then
  if [[ ${#LENIENT[@]} -gt 0 ]]; then
    log_info "[dry-run] would run: ddev composer config --no-plugins allow-plugins.mglaman/composer-drupal-lenient true"
    log_info "[dry-run] would run: ddev composer config --json --merge extra.drupal-lenient.allowed-list '$LENIENT_JSON'"
  fi
  log_info "[dry-run] would run: ddev composer require --dev -W --no-interaction ${SPECS[*]}"
  log_info "[dry-run] then the smoke test and lock-sync.sh --dir $ROOT"
  STATUS="dry-run"; emit_json; exit 0
fi

cd "$ROOT"

# --- Lenient dependencies: before the install, and also when the toolchain is
# already in place (a list changed after the first install still applies) ----
if [[ ${#LENIENT[@]} -gt 0 ]]; then
  composer_allow_plugin "$ROOT" mglaman/composer-drupal-lenient \
    || log_warn "Could not allow the Composer plugin mglaman/composer-drupal-lenient."
  log_warn "Lenient dependencies on this test-bed only (DRUPILOT_LENIENT_DEPS): $LENIENT_JSON — their drupal/core constraint is ignored here; tests passing with them do not show they support this core."
  ddev composer config --json --merge extra.drupal-lenient.allowed-list "$LENIENT_JSON" >/dev/null 2>&1 < /dev/null \
    || log_warn "Could not add $LENIENT_JSON to extra.drupal-lenient.allowed-list."
fi

# --- Install ----------------------------------------------------------------------
if all_exact_installed; then
  log_ok "Every package is already installed at its pinned version — Composer not run."
  STATUS="unchanged"
else
  # On your own site (not a test-bed drupilot built), what the toolchain
  # changes is kept first, once: remove-toolchain.sh takes exactly that out.
  [[ "$(testbed_kind "$ROOT")" != "none" ]] || toolchain_origin_snapshot "$ROOT"
  # Composer plugins the toolchain relies on must be allowed explicitly, or a
  # non-interactive require refuses to run them.
  for plugin in phpstan/extension-installer dealerdirect/phpcodesniffer-composer-installer; do
    composer_allow_plugin "$ROOT" "$plugin" \
      || log_warn "Could not allow the Composer plugin $plugin."
  done
  testbed_allow_advisories "$ROOT"
  CLOG="$(mktemp "${TMPDIR:-/tmp}/drupilot-composer.XXXXXX")"
  trap 'rm -f "$CLOG" 2> /dev/null || true' EXIT
  # require_specs -> Composer's output on STDERR and, for the diagnosis, in CLOG.
  require_specs() { ddev composer require --dev -W --no-interaction "${SPECS[@]}" 2>&1 < /dev/null | tee "$CLOG" >&2; }
  log_step "ddev composer require --dev -W --no-interaction ${SPECS[*]}"
  COMPOSER_RAN=true
  if require_specs; then
    STATUS="installed"
  elif [[ "$EFFECTIVE_SOURCE" != "range" ]]; then
    log_warn "The pinned toolchain ($EFFECTIVE_SOURCE) does not resolve against this project; retrying with the .packages ranges."
    FALLBACK=true
    build_specs range
    EFFECTIVE_SOURCE="range"
    show_specs
    if require_specs; then
      STATUS="installed"
    else
      STATUS="composer-failed"
    fi
  else
    STATUS="composer-failed"
  fi
  if [[ "$STATUS" == "composer-failed" ]]; then
    log_err "Composer could not install the toolchain (see its output above)."
    if composer_advisory_block "$CLOG"; then
      log_err "It refused a version with a security advisory, and on your own site drupilot leaves that check on. Update the affected packages first ('ddev composer audit' lists them). When drupal/core-recommended pins the affected version and no newer core is out, require drupal/core instead of it: Composer can then take the fixed release."
    fi
    emit_json; exit 1
  fi
  log_ok "Toolchain installed."
fi

# PHPCS: coder's installer plugin registers the standards; report if it did not.
if ddev exec vendor/bin/phpcs -i 2>/dev/null | grep_q 'DrupalPractice'; then
  log_ok "PHPCS standards Drupal + DrupalPractice are registered."
else
  log_warn "phpcs -i does not list Drupal/DrupalPractice yet (run-phpcs.sh registers installed_paths on its first run)."
fi

# --- Smoke test + lock --------------------------------------------------------------
SMOKE_RC=0
run_smoke || SMOKE_RC=3

if bash "$(plugin_root)/scripts/env/lock-sync.sh" --dir "$ROOT" >/dev/null 2>&1; then
  LOCK_SYNCED=true
  # A refreshed lock names its cell; a 0.9 lock reused as is stays legacy_v1.
  [[ "$CELL" == "legacy_v1" ]] || DRUPILOT_PROJECT_DIR="$ROOT" lock_set .toolchain_cell "$CELL" \
    || log_warn "Could not record the toolchain cell in the lock."
  # The lenient list in effect (also a bed made lenient before, or by hand).
  _lj="$(lenient_packages "$ROOT")"
  if [[ "$_lj" != "[]" || -n "$(DRUPILOT_PROJECT_DIR="$ROOT" lock_get .lenient_packages "")" ]]; then
    DRUPILOT_PROJECT_DIR="$ROOT" lock_set_json .lenient_packages "$_lj" \
      || log_warn "Could not record the lenient packages in the lock."
  fi
  log_info "Lock re-synced: $(drupilot_lock_file "$ROOT")"
else
  log_warn "Could not re-sync the lock (lock-sync.sh)."
fi

if [[ "$SMOKE_RC" != "0" ]]; then
  STATUS="smoke-failed"
  if [[ "$EFFECTIVE_SOURCE" != "reference" ]]; then
    log_warn "This set was resolved from the $EFFECTIVE_SOURCE; re-run with '--source reference' to install the known-good set."
  fi
  emit_json; exit 3
fi
emit_json
exit 0
