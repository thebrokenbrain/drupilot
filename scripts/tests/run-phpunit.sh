#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/tests/run-phpunit.sh
# Run a Drupal extension's PHPUnit suite inside the DDEV environment.
#
# Gates the 'test' profile first (Docker + daemon + DDEV). Runs PHPUnit against
# the Drupal core configuration (web/core) for the selected test group(s) —
# the subject's tests/src/<group> and each submodule's (modules/foo/tests/src/
# <group>, one PHPUnit run per directory) —, using the drupal_runner prefix ('ddev exec' when the environment is up). For
# JavaScript tests it verifies the Selenium add-on is reachable. With
# --coverage it adds text + HTML coverage reports.
#
# Failures are NEVER silenced: the failing PHPUnit output is surfaced and the
# script exits non-zero so callers (the /drupilot-test command, the
# drupal-test-engineer agent) know to iterate.
#
# Usage:
#   run-phpunit.sh --subject DIR
#                  [--type unit|kernel|functional|js|all]
#                  [--coverage] [--filter EXPR]
#                  [--baseline | --baseline-from-last | --no-baseline]
#                  [--no-record] [--result-file FILE] [--leg CURRENT|PHP_LOW]
#
#   --baseline           record this run as the PRE-PORT test baseline
#                        (test-baseline.json in the subject's state dir) instead
#                        of last-test.json. Take it before Rector touches the
#                        code. A red baseline is expected and still exits 0 once
#                        recorded (2 when the environment blocked the run).
#                        One of the same code on an older core, taken before a
#                        site's core update, is kept: what that update broke is
#                        then a regression, not a pre-existing failure.
#   --baseline-from-last promote the current last-test.json (it must carry
#                        per-test results) to the baseline without running
#                        anything, e.g. the green post-port run before a refactor.
#   --no-baseline        ignore a recorded baseline for this run's verdict.
#   --no-record          write neither last-test.json nor the baseline (used by
#                        negative-control.sh so a deliberate red run never
#                        clobbers the real preservation verdict).
#   --result-file FILE   also write this run's JSON record to FILE (works with
#                        --no-record).
#   --leg L              the test leg of the upgrade plan's test_matrix (AR-06,
#                        T-M5-11): CURRENT (default) is the run above, on the
#                        test-bed's PHP. PHP_LOW runs the Unit and Kernel
#                        groups (a Functional test's site is served by the
#                        bed's own PHP) with the leg's lower PHP, through that
#                        PHP's binary in the DDEV web container
#                        (/usr/bin/phpX.Y); a plan without the leg is a no-op.
#                        Its failures are classified against the baseline like
#                        any other. Its record goes to last-test.json's
#                        legs.PHP_LOW (its time to meta.legs), only over a
#                        CURRENT run of the same sources, and the top-level
#                        preservation becomes the stronger of the two legs'
#                        (regression > not-verified-unbaselined >
#                        pre-existing-failures > verified-partial; a blocked,
#                        stale or narrowed PHP_LOW leg counts as
#                        verified-partial at most), a red one making status
#                        failed; the CURRENT verdict stays in legs.CURRENT. A
#                        CURRENT run keeps the PHP_LOW leg while the plan has
#                        it, marked stale on other sources. A module without a
#                        frozen plan of its own, exit 2; a PHP that cannot
#                        load the bed's vendor tree blocks the leg. PREVIOUS_MAJOR
#                        is static: verify-core-matrix.sh checks it.
#
# Output:
#   The PHPUnit output streams through to STDOUT/STDERR unmodified, followed by
#   a short English pass/fail summary on STDERR. The verdict is persisted to
#   last-test.json in the subject's state dir (see "preservation" below).
#
# Per-test results: each group also runs with PHPUnit's --log-junit (a scratch
# file under <drupal_root>/.drupilot/phpunit/, removed after parsing), so the
# record lists every executed test as pass/fail/error/skipped. A group whose
# PHPUnit exits 0 but executed no test ("No tests executed!", e.g. a --filter
# that matches nothing in it) counts as EMPTY, never as passed. A group that
# failed without writing any test result (PHPUnit itself died) is "crashed".
#
# Baseline comparison (N6): when test-baseline.json exists (and --no-baseline is
# not given), every failing test is compared with the baseline: a test that
# failed before AND fails now is "pre-existing"; a test that passed before and
# fails now is a regression; a failing test the baseline never ran counts as a
# regression too (it cannot be shown to pre-exist). A failing test the baseline
# could not MEANINGFULLY run is "not-baselined" (an explicit unverified bucket,
# never pre-existing): its baseline group crashed without per-test results
# (basis baseline-group-crashed), or its baseline failure was the environment
# refusing the un-ported module — "Unable to install modules: module 'x' is
# incompatible with this version of Drupal core" on the Drupal 11 test-bed —
# rather than the behavior under test (basis baseline-not-installable). Its
# post-port failure says nothing about what the port changed, so it blocks a
# pre-existing-failures verdict (see not-verified-unbaselined below). The
# record's `baseline` object lists regressions / not_baselined / pre_existing /
# fixed, and flags a failure whose message changed (it may now fail for another
# reason).
#
# PHPUnit itself comes from drupal/core-dev, which a plain recommended-project
# does not ship. When the subject has tests but vendor/bin/phpunit is missing,
# the run is recorded as `not-verified-blocked` (never as a false regression)
# and the actionable install command is printed, matched to the installed core
# (core_dev_requirement in common.sh), e.g.:
#   ddev composer require --dev "drupal/core-dev:~11.4.8" -W
#
# Stage: a recorded whole-suite run (--type all, no --filter) whose
# preservation is verified or verified-partial also marks the subject's
# `tested` stage in state.json (phase_record in common.sh); every recorded
# run refreshes the test verdict state.json carries (state_refresh).
#
# Exit codes:
#   0  -> all selected test groups passed (or there was nothing to run); with
#         --baseline / --baseline-from-last: the baseline was recorded, even red.
#   1  -> usage/internal error.
#   2  -> a hard 'test' requirement is missing: the preflight gate failed, no
#         Drupal root was found, DDEV is down, PHPUnit (drupal/core-dev) is
#         not installed, or the environment gives the tests no database.
#   3  -> at least one test group failed (also when every failure is
#         pre-existing: the suite is not green; read `preservation`).
# =============================================================================
set -euo pipefail

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SUBJECT=""
TYPE="all"
COVERAGE=0
FILTER=""
RECORD=1
BASELINE_MODE=""      # "" | run | from-last
USE_BASELINE=1
RESULT_FILE=""
RECORD_FAILED=0
LEG="CURRENT"

usage() { print_usage "$0"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --subject) SUBJECT="${2:-}"; shift 2;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --type) TYPE="${2:-all}"; shift 2;;
    --type=*) TYPE="${1#*=}"; shift;;
    --coverage) COVERAGE=1; shift;;
    --filter) FILTER="${2:-}"; shift 2;;
    --filter=*) FILTER="${1#*=}"; shift;;
    --baseline) BASELINE_MODE="run"; shift;;
    --baseline-from-last) BASELINE_MODE="from-last"; shift;;
    --no-baseline) USE_BASELINE=0; shift;;
    --no-record) RECORD=0; shift;;
    --result-file) RESULT_FILE="${2:-}"; shift 2;;
    --result-file=*) RESULT_FILE="${1#*=}"; shift;;
    --leg) LEG="${2:-}"; shift 2 || die "--leg needs a value" 1;;
    --leg=*) LEG="${1#*=}"; shift;;
    -h|--help) usage; exit 0;;
    *) log_warn "Unknown argument: $1"; shift;;
  esac
done

[[ -n "$SUBJECT" ]] || die "Missing --subject DIR (path to the module/theme under test)." 1
[[ -d "$SUBJECT" ]] || die "Subject directory not found: $SUBJECT" 1
SUBJECT="$(cd "$SUBJECT" 2>/dev/null && pwd)" || die "Cannot resolve subject path: $SUBJECT" 1

case "$TYPE" in
  unit|kernel|functional|js|all) : ;;
  *) die "Invalid --type '$TYPE' (use unit|kernel|functional|js|all)." 1;;
esac
[[ -n "$BASELINE_MODE" && "$RECORD" == "0" ]] && die "--baseline/--baseline-from-last record a baseline; they cannot be combined with --no-record." 1
case "$LEG" in
  CURRENT) : ;;
  PHP_LOW)
    [[ -z "$BASELINE_MODE" ]] || die "--leg PHP_LOW records no baseline (the baseline is the CURRENT leg's)." 1
    case "$TYPE" in all|unit|kernel) : ;; *) die "The PHP_LOW leg runs the Unit and Kernel groups only (--type all, unit or kernel)." 1;; esac
    have_cmd jq || die "jq is required to run a test leg." 1;;
  PREVIOUS_MAJOR) die "PREVIOUS_MAJOR is a static leg: verify-core-matrix.sh checks it." 1;;
  *) die "Invalid --leg '$LEG' (use CURRENT or PHP_LOW)." 1;;
esac
if [[ -n "$BASELINE_MODE" ]] && ! have_cmd jq; then die "jq is required to record a test baseline." 1; fi

STATE_DIR="$(project_state_dir "$SUBJECT")"
usage_mark "$SUBJECT"   # port-cost.sh
BASELINE_FILE="$STATE_DIR/test-baseline.json"

# --baseline-from-last: promote the last recorded run (it must carry per-test
# results, i.e. it was written by this version) to the baseline. No test runs,
# so no gate is needed.
if [[ "$BASELINE_MODE" == "from-last" ]]; then
  have_cmd jq || die "jq is required to promote last-test.json to the baseline." 1
  [[ -r "$STATE_DIR/last-test.json" ]] || die "No last-test.json for $SUBJECT yet: run the suite first (or use --baseline)." 1
  jq -e '(.tests | type) == "array"' "$STATE_DIR/last-test.json" >/dev/null 2>&1 \
    || die "last-test.json has no per-test results (recorded by an older drupilot): re-run with --baseline instead." 1
  jq --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{source:"last-test", taken_at:$at, recorded_at:(.recorded_at // null),
      subject_digest:(.subject_digest // null), digest_algo:(.digest_algo // null), git_head:(.git_head // null),
      type, filter:(.filter // null), status, ran, passed, failed, skipped,
      executed:(.executed // null), group_results:(.group_results // []), tests}' \
    "$STATE_DIR/last-test.json" > "$BASELINE_FILE.tmp" && mv "$BASELINE_FILE.tmp" "$BASELINE_FILE"
  log_ok "Baseline recorded from last-test.json: $BASELINE_FILE ($(jq '.tests | length' "$BASELINE_FILE") test result(s))."
  exit 0
fi

# ---------------------------------------------------------------------------
# Gate: the 'test' profile (Docker + daemon + DDEV).
# Abort cleanly with the actionable report and no side effects if it fails.
# ---------------------------------------------------------------------------
PREFLIGHT="$(plugin_root)/scripts/env/preflight.sh"
if [[ -x "$PREFLIGHT" || -f "$PREFLIGHT" ]]; then
  # The human preflight report is diagnostics: STDERR, never mixed into the
  # PHPUnit stream on STDOUT.
  if ! bash "$PREFLIGHT" --profile test --subject "$SUBJECT" >&2; then
    die "Cannot run tests: the 'test' requirements are not satisfied (see the report above)." 2
  fi
else
  die "preflight.sh not found at $PREFLIGHT — cannot verify the test environment." 1
fi

# ---------------------------------------------------------------------------
# Locate the Drupal root and the runner. PHPUnit needs the core tree (web/core)
# and the environment to be up.
# ---------------------------------------------------------------------------
DRUPAL_ROOT="$(find_drupal_root "$SUBJECT" 2>/dev/null || true)"
[[ -n "$DRUPAL_ROOT" ]] || die "No Drupal root found above $SUBJECT (run /drupilot-setup first)." 2

cd "$DRUPAL_ROOT" || die "Cannot enter Drupal root: $DRUPAL_ROOT" 1

# Tests need the DDEV stack (DB, Selenium): start a stopped project explicitly.
ddev_ensure_running "$DRUPAL_ROOT" \
  || die "The DDEV environment for $DRUPAL_ROOT is not running and could not be started. Start it with: ddev start" 2
if ! ddev_running "$DRUPAL_ROOT"; then
  die "The DDEV environment for $DRUPAL_ROOT is not running. Start it with: ddev start" 2
fi

# shellcheck disable=SC2206,SC2207  # intentional word-split: runner is a command prefix.
RUNNER=( $(drupal_runner "$DRUPAL_ROOT") )

# The root as PHPUnit sees it (the container's path through DDEV), for the
# files PHPUnit writes: core's test bootstrap changes the working directory to
# the docroot, and PHPUnit 9 (Drupal 10) resolves a relative output path only
# after that, so its JUnit log landed under web/ and every test looked not
# executed (lab v110, custom_tokens on 10.6.23).
RUN_ROOT="$DRUPAL_ROOT"
if [[ ${#RUNNER[@]} -gt 0 ]]; then
  RUN_ROOT="$("${RUNNER[@]}" pwd < /dev/null 2> /dev/null | tr -d '\r' | sed -n '1p' || true)"
fi
case "$RUN_ROOT" in /*) RUN_ROOT="$RUN_ROOT/";; *) RUN_ROOT="";; esac

# The environment of each group through DDEV (ddev_test_env). The add-ons set
# SIMPLETEST_BASE_URL=http://web for the whole container, which Selenium (in
# another container) needs; a Unit, Kernel or Functional test then reaches the
# site over the DDEV network, from the web container's own network address. A
# test that expects the client address 127.0.0.1, as on core's CI
# (http://localhost), fails there although the module is right (training run
# module 11, nodeviewcount), so those groups get http://localhost;
# FunctionalJavascript keeps it. A container without SIMPLETEST_DB gets DDEV's
# database: a baseline taken before the setup had every test fail on it (the
# 1.1 site test).
NONJS_ENV=(); JS_ENV=()
if [[ ${#RUNNER[@]} -gt 0 ]]; then
  while IFS= read -r _l; do [[ -n "$_l" ]] && NONJS_ENV+=("$_l"); done < <(ddev_test_env "$DRUPAL_ROOT" web)
  while IFS= read -r _l; do [[ -n "$_l" ]] && JS_ENV+=("$_l"); done < <(ddev_test_env "$DRUPAL_ROOT" js)
  [[ ${#NONJS_ENV[@]} -eq 0 ]] || NONJS_ENV=(env "${NONJS_ENV[@]}")
  [[ ${#JS_ENV[@]} -eq 0 ]] || JS_ENV=(env "${JS_ENV[@]}")
fi

# PHPUnit lives in core; use the core configuration explicitly.
PHPUNIT=( vendor/bin/phpunit -c web/core )
if [[ ! -f "$DRUPAL_ROOT/web/core/phpunit.xml.dist" && ! -f "$DRUPAL_ROOT/web/core/phpunit.xml" ]]; then
  log_warn "No phpunit.xml(.dist) under web/core — PHPUnit may need configuration; continuing with -c web/core."
fi

# env_failure_only GROUP -> 0 when every recorded test of GROUP failed because
# Drupal's test classes found no database or base URL in the environment.
env_failure_only() {
  awk -F '\t' -v g="$1" '$1 == g { n++; if ($0 ~ /You must provide a SIMPLETEST_(DB|BASE_URL) environment variable/) m++ }
    END { exit !(n > 0 && n == m) }' "$TESTS_TSV"
}

# PHPUnit 9 (Drupal 10 and older) exits 1 when every test passed but Symfony's
# deprecation helper counted a notice: its report says so after the result
# line. That is a green run (the site test "El Fogon": the baseline called two
# green groups failed). Its output is kept only there.
KEEP_OUT=0; _cv="$(drupal_core_version "$DRUPAL_ROOT" 2> /dev/null || true)"
[[ "${_cv%%.*}" =~ ^[0-9]+$ && "${_cv%%.*}" -le 10 ]] && KEEP_OUT=1
# deprecations_only OUTPUT ROWS -> 0 when a failing exit code only stands for
# deprecation notices: tests ran, none failed (ROWS: parse_junit), the result
# line is OK with no risky test, and the notices are listed.
deprecations_only() {
  [[ -s "$1" && -n "$2" ]] || return 1
  printf '%s\n' "$2" | awk -F '\t' '$3 != "pass" && $3 != "skipped" { bad = 1 } END { exit bad }' || return 1  # sigpipe-ok: reads all its input
  grep_q -E 'Remaining ([a-z]+ )?deprecation notices \([0-9]+\)' "$1" || return 1
  grep_q -E 'OK \([0-9]+ tests?,|OK, but' "$1" || return 1
  if grep_q -E '(Risky|Warnings): [0-9]+' "$1"; then return 1; fi
  return 0
}

# Subject path relative to the Drupal root: resolves identically on host and in
# the container, which is what drupal_runner relies on.
SUBJECT_REL="${SUBJECT#"$DRUPAL_ROOT"/}"

# The PHP_LOW leg: the plan's lower PHP, through its binary in the DDEV web
# container (or on the host). No such leg in the plan: nothing to run. No
# binary: the leg is blocked (recorded, exit 2).
LEG_PHP=""; LEG_CORE=""; LEG_BLOCK=""
# The plan's PHP_LOW leg (read for a CURRENT run too: a kept leg must still be
# the plan's). No frozen plan of this module: the leg cannot be resolved.
PLAN_OWN="$(plan_get_own "$SUBJECT" '.subject.machine_name')"
PLAN_LOW_PHP=""
if [[ -n "$PLAN_OWN" ]]; then
  PLAN_LOW_PHP="$(plan_get_own "$SUBJECT" '[.test_matrix[]? | select(.leg == "PHP_LOW")][0].php // empty')"
fi
if [[ "$LEG" == "PHP_LOW" ]]; then
  [[ -n "$PLAN_OWN" ]] || die "The PHP_LOW leg comes from this module's frozen upgrade plan, and the Drupal root holds none for it (another module's, or none): run /drupilot-setup for it first." 2
  LEG_PHP="$PLAN_LOW_PHP"
  LEG_CORE="$(plan_get_own "$SUBJECT" '[.test_matrix[]? | select(.leg == "PHP_LOW")][0].core // empty')"
  if [[ -z "$LEG_PHP" ]]; then
    log_info "The upgrade plan has no PHP_LOW leg (the test-bed's PHP is already the lowest of the window it supports): nothing to run."
    exit 0
  fi
  [[ "$LEG_PHP" =~ ^[0-9]+\.[0-9]+$ ]] || die "The plan's PHP_LOW leg names no PHP version ('$LEG_PHP')." 1
  if [[ ${#RUNNER[@]} -gt 0 ]]; then
    if "${RUNNER[@]}" test -x "/usr/bin/php$LEG_PHP" < /dev/null > /dev/null 2>&1; then
      PHPUNIT=( "/usr/bin/php$LEG_PHP" vendor/bin/phpunit -c web/core )
    else
      LEG_BLOCK="the DDEV web container has no /usr/bin/php$LEG_PHP (the PHP_LOW leg's PHP)"
    fi
  elif have_cmd "php$LEG_PHP"; then
    PHPUNIT=( "php$LEG_PHP" vendor/bin/phpunit -c web/core )
  else
    LEG_BLOCK="no php$LEG_PHP on the host (the PHP_LOW leg's PHP)"
  fi
  # The leg's PHP must load the bed's vendor tree (Composer's platform check,
  # the extensions): else the leg is blocked, never a crashed (red) group.
  if [[ -z "$LEG_BLOCK" ]]; then
    # (Arguments with no space or quote: an older ddev exec joins them.)
    _probe="$(${RUNNER[@]+"${RUNNER[@]}"} "${PHPUNIT[0]}" vendor/bin/phpunit --version < /dev/null 2>&1 || true)"
    case "$_probe" in
      *PHPUnit*) : ;;
      *) LEG_BLOCK="PHP $LEG_PHP cannot load the test-bed's vendor tree ($(printf '%s' "$_probe" | tr '\n' ' ' | cut -c1-200))";;
    esac
  fi
  if [[ "$COVERAGE" == "1" ]]; then log_warn "--coverage is ignored on the PHP_LOW leg."; COVERAGE=0; fi
  log_step "Test leg PHP_LOW: PHP $LEG_PHP on core ${LEG_CORE:-?} (Unit and Kernel groups)"
fi

# ---------------------------------------------------------------------------
# Build the list of test groups to run, in the canonical fast-to-slow order.
# Each group maps to its tests/src/<Dir> directory under the subject.
# ---------------------------------------------------------------------------
# NOTE: never name this array GROUPS — that is a bash special variable (the
# user's group IDs) and assignments to it are silently ignored, which once made
# this loop iterate over GIDs and run no test at all. scripts/dev/check.sh's
# special-vars gate guards against the whole class.
declare -a TEST_GROUPS=()
case "$TYPE" in
  unit)       TEST_GROUPS=(Unit);;
  kernel)     TEST_GROUPS=(Kernel);;
  functional) TEST_GROUPS=(Functional);;
  js)         TEST_GROUPS=(FunctionalJavascript);;
  all)        TEST_GROUPS=(Unit Kernel Functional FunctionalJavascript);;
esac
# A Functional test's site is served by the bed's own PHP: the PHP_LOW leg
# runs the groups whose code runs in the PHPUnit process only.
[[ "$LEG" != "PHP_LOW" || "$TYPE" != "all" ]] || TEST_GROUPS=(Unit Kernel)
# Self-check: the list must hold test-group names, nothing else.
for _g in "${TEST_GROUPS[@]}"; do
  case "$_g" in
    Unit|Kernel|Functional|FunctionalJavascript) : ;;
    *) die "Internal error: unexpected test group '$_g' (the group list was clobbered)." 1;;
  esac
done

# group_dirs <group> -> the subject-relative tests/src/<group> directories that
# hold at least one *Test.php: the subject's own and its submodules'
# (subject_test_dirs).
group_dirs() {
  local d
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    if [[ -n "$(find "$SUBJECT/$d" -type f -name '*Test.php' 2>/dev/null | sed -n '1p')" ]]; then printf '%s\n' "$d"; fi
  done < <(subject_test_dirs "$SUBJECT" "$1")
  return 0
}
# group_has_tests <group> -> 0 when one of its directories holds a *Test.php.
group_has_tests() { [[ -n "$(group_dirs "$1")" ]]; }

# Whether the subject ships ANY PHPUnit test (any group), independent of
# --type: lets the report tell "no tests in the selected scope" apart from "the
# subject ships no tests" (F14).
SUBJECT_HAS_TESTS="false"
for _g in Unit Kernel Functional FunctionalJavascript; do
  if group_has_tests "$_g"; then SUBJECT_HAS_TESTS="true"; fi
done

# The selected groups that actually contain tests.
declare -a GROUPS_WITH_TESTS=()
for _g in "${TEST_GROUPS[@]}"; do
  group_has_tests "$_g" && GROUPS_WITH_TESTS+=("$_g")
done

needs_selenium() {
  local g="$1"
  [[ "$g" == "FunctionalJavascript" ]]
}

# detect_selenium_host -> the webdriver service hostname, READ from the generated
# DDEV compose YAML rather than assumed (the add-on/DDEV version can change it).
# Falls back to the conventional 'selenium-chrome'.
detect_selenium_host() {
  local f host
  for f in "$DRUPAL_ROOT"/.ddev/docker-compose.*selenium*.yaml "$DRUPAL_ROOT"/.ddev/*selenium*.yaml; do
    [[ -f "$f" ]] || continue
    # The service name under 'services:' is the reachable host: grab the first
    # indented "<name>:" line that mentions selenium.
    host="$(grep -oE '^[[:space:]]+[A-Za-z0-9_-]+:' "$f" 2>/dev/null \
      | sed -E 's/[[:space:]:]//g' | grep -i selenium | sed -n '1p')"
    [[ -n "$host" ]] && { printf '%s' "$host"; return 0; }
  done
  printf 'selenium-chrome'
}

# selenium_ready -> 0 if the Selenium service answers inside the container.
# Best-effort: checks the add-on YAML and the container DNS using the host READ
# from the YAML. We never hard fail here for non-js runs; the per-group guard
# below decides whether to skip (and records the reason).
selenium_ready() {
  local f found=0
  for f in "$DRUPAL_ROOT"/.ddev/docker-compose.*selenium*.yaml "$DRUPAL_ROOT"/.ddev/*selenium*; do
    [[ -e "$f" ]] && { found=1; break; }
  done
  [[ "$found" == "1" ]] || return 1
  local host; host="$(detect_selenium_host)"
  ${RUNNER[@]+"${RUNNER[@]}"} sh -c "getent hosts '$host' >/dev/null 2>&1 || nc -z '$host' 4444 2>/dev/null" \
    >/dev/null 2>&1
}

# ---------------------------------------------------------------------------
# Coverage flags. Coverage needs a driver (PCOV, or Xdebug in coverage mode) in
# the PHP that runs PHPUnit. Without one, PHPUnit only warns, and a
# failOnWarning configuration turns that warning into a failed group: a false
# regression. So the driver is checked first, and without one the tests run
# without coverage flags and the record says nothing was collected.
# ---------------------------------------------------------------------------
declare -a COVERAGE_ARGS=() COVERAGE_ENV=()
# coverage_driver -> pcov | xdebug | none, for the PHP that runs PHPUnit.
coverage_driver() {
  local mods
  mods="$(${RUNNER[@]+"${RUNNER[@]}"} php -m < /dev/null 2>/dev/null || true)"
  if printf '%s\n' "$mods" | grep_q -ix 'pcov'; then echo pcov
  elif printf '%s\n' "$mods" | grep_q -ix 'xdebug'; then echo xdebug
  else echo none; fi
  return 0
}
COV_DRIVER=""
if [[ "$COVERAGE" == "1" ]]; then
  COV_DRIVER="$(coverage_driver)"
  case "$COV_DRIVER" in
    none)
      log_warn "--coverage: no coverage driver (PCOV, or Xdebug) is loaded in the PHP that runs PHPUnit$([[ ${#RUNNER[@]} -gt 0 ]] && printf ' (the DDEV web container)'); the tests run without coverage. Enable one (e.g. \`ddev xdebug on\`, or PCOV in the container) to collect it."
      ;;
    xdebug) COVERAGE_ENV=(env XDEBUG_MODE=coverage);;
  esac
fi
if [[ "$COVERAGE" == "1" && "$COV_DRIVER" != "none" ]]; then
  # Coverage HTML is a developer-facing output, so it goes to the single visible,
  # gitignored .drupilot/ artifacts dir at the Drupal root (project_artifacts_dir).
  # Because that dir is under the root (mounted at /var/www/html in DDEV), the same
  # relative '.drupilot/coverage/...' path resolves on the host and in the container.
  COV_HTML_REL=".drupilot/coverage/${SUBJECT_REL//\//_}"
  if [[ ${#RUNNER[@]} -gt 0 ]]; then
    # Inside the container: a path relative to the Drupal root.
    mkdir -p "$DRUPAL_ROOT/$COV_HTML_REL" 2>/dev/null || true
    COVERAGE_ARGS=(--coverage-text "--coverage-html=$RUN_ROOT$COV_HTML_REL")
    log_info "Coverage HTML will be written under: $DRUPAL_ROOT/$COV_HTML_REL"
  else
    # Host run: the absolute artifacts dir (project_artifacts_dir resolves the
    # Drupal root from its argument, landing in $DRUPAL_ROOT/.drupilot/coverage).
    COV_HTML_DIR="$(project_artifacts_dir "$DRUPAL_ROOT")/coverage/${SUBJECT_REL//\//_}"
    mkdir -p "$COV_HTML_DIR" 2>/dev/null || true
    COVERAGE_ARGS=(--coverage-text "--coverage-html=$COV_HTML_DIR")
    log_info "Coverage HTML will be written to: $COV_HTML_DIR"
  fi
fi

declare -a FILTER_ARGS=()
[[ -n "$FILTER" ]] && FILTER_ARGS=(--filter "$FILTER")

# ---------------------------------------------------------------------------
# Per-test results. PHPUnit writes a JUnit XML per group under the Drupal root
# (.drupilot/phpunit/, the gitignored artifacts dir) so the same relative path
# resolves on the host and inside the container; it is parsed on the host and
# removed. TESTS_TSV accumulates "group<TAB>id<TAB>status<TAB>message" lines.
# ---------------------------------------------------------------------------
JUNIT_REL=".drupilot/phpunit"
mkdir -p "$DRUPAL_ROOT/$JUNIT_REL" 2>/dev/null || true
[[ -f "$DRUPAL_ROOT/.drupilot/.gitignore" ]] || printf '*\n' > "$DRUPAL_ROOT/.drupilot/.gitignore" 2>/dev/null || true
TESTS_TSV="$(mktemp "${TMPDIR:-/tmp}/drupilot-phpunit.XXXXXX")"
GROUPS_TSV="$(mktemp "${TMPDIR:-/tmp}/drupilot-phpunit-groups.XXXXXX")"
# The per-test JSON (and the baseline comparison built from it) grows with the
# suite: a large one exceeds the kernel's per-argument limit (MAX_ARG_STRLEN,
# 128 KiB on Linux) if passed as `jq --argjson`. Those payloads therefore go
# to jq as files (--slurpfile), never on the command line.
TESTS_JSON_FILE="$(mktemp "${TMPDIR:-/tmp}/drupilot-phpunit-tests.XXXXXX")"
BASELINE_JSON_FILE="$(mktemp "${TMPDIR:-/tmp}/drupilot-phpunit-baseline.XXXXXX")"
_rp_cleanup() { rm -f "$TESTS_TSV" "$GROUPS_TSV" "$TESTS_JSON_FILE" "$BASELINE_JSON_FILE" "$DRUPAL_ROOT/$JUNIT_REL"/junit-$$-*.xml 2>/dev/null; return 0; }
trap _rp_cleanup EXIT

# parse_junit <group> <file> -> TSV lines on stdout, one per <testcase>:
# group, Class::method (data-set suffix kept), pass|fail|error|skipped, and the
# first meaningful line of the failure message (entities decoded, <= 240 chars).
# Line-based on purpose: PHPUnit writes one element per line. mawk/BSD-safe.
parse_junit() {
  [[ -s "$2" ]] || return 0
  awk -v grp="$1" '
    function attr(s, a,   i, r) { i = index(s, " " a "=\""); if (!i) return ""; r = substr(s, i + length(a) + 3); i = index(r, "\""); return substr(r, 1, i - 1) }
    function dec(s) { gsub(/&quot;/, "\"", s); gsub(/&#039;|&apos;/, "\047", s); gsub(/&lt;/, "<", s); gsub(/&gt;/, ">", s); gsub(/&#10;/, " ", s); gsub(/&amp;/, "\\&", s); gsub(/\t/, " ", s); return s }
    function flush() { if (cur != "") printf "%s\t%s\t%s\t%s\n", grp, cur, st, substr(msg, 1, 240); cur = ""; inmsg = 0 }
    /<testcase / { flush(); cur = dec(attr($0, "class")) "::" dec(attr($0, "name")); nm = dec(attr($0, "name")); st = "pass"; msg = ""; if ($0 ~ /\/>[ \t]*$/) flush(); next }
    cur == "" { next }
    /<failure|<error/ {
      st = ($0 ~ /<failure/) ? "fail" : "error"
      m = $0; sub(/^[^>]*>/, "", m); sub(/<\/(failure|error)>.*$/, "", m); m = dec(m)
      inmsg = 1
      if (m != "" && index(m, "::" nm) == 0) { msg = m; inmsg = 0 }
      if ($0 ~ /<\/(failure|error)>/) inmsg = 0
      next
    }
    /<skipped/ { if (st == "pass") st = "skipped"; next }
    /<\/testcase>/ { flush(); next }
    inmsg == 1 { m = $0; sub(/<\/(failure|error)>.*$/, "", m); m = dec(m); if (m != "") { msg = m; inmsg = 0 } }
    END { flush() }
  ' "$2"
  return 0
}

# ---------------------------------------------------------------------------
# Run each group. Never silence failures: stream output and record the result.
# ---------------------------------------------------------------------------
RAN=0
PASSED=0
FAILED=0
SKIPPED=0
EMPTY=0
EXECUTED=0
declare -a EMPTY_GROUPS=()
SELENIUM_NOTE=""
BLOCKED_REASON=""
PHPUNIT_MISSING=0
ENV_BLOCKED=0   # PHPUnit missing / not executable: an environment blocker (exit 2)
declare -a FAILED_GROUPS=()
declare -a SKIPPED_GROUPS=()

# ---------------------------------------------------------------------------
# PHPUnit availability. drupal/recommended-project does not ship PHPUnit; it
# comes from drupal/core-dev. Without it every group would "fail" with exit 127
# and be recorded as a false regression — so detect it up front and record an
# honest not-verified-blocked verdict with the actionable install command.
# Only checked when there is something to run.
# ---------------------------------------------------------------------------
if [[ ${#GROUPS_WITH_TESTS[@]} -gt 0 ]] && ! phpunit_available "$DRUPAL_ROOT"; then
  PHPUNIT_MISSING=1; ENV_BLOCKED=1
  CORE_DEV_REQ="$(core_dev_requirement "$DRUPAL_ROOT")"
  BLOCKED_REASON="PHPUnit is not installed (vendor/bin/phpunit missing): install drupal/core-dev matching the installed core with: ddev composer require --dev \"$CORE_DEV_REQ\" -W"
  log_err "PHPUnit is not installed in $DRUPAL_ROOT (vendor/bin/phpunit is missing)."
  log_err "It ships with drupal/core-dev, which must match the installed core ($(drupal_core_version "$DRUPAL_ROOT" || true))."
  log_plain "  Install it (inside DDEV), then re-run:"
  log_plain "    (cd \"$DRUPAL_ROOT\" && ddev composer require --dev \"$CORE_DEV_REQ\" -W)"
  log_plain "    bash \"$(plugin_root)/scripts/env/lock-sync.sh\" --dir \"$DRUPAL_ROOT\"   # freeze it in the lock"
fi

run_group() {
  local group="$1"
  local -a dirs=()
  local d
  while IFS= read -r d; do [[ -n "$d" ]] && dirs+=("$SUBJECT_REL/$d"); done < <(group_dirs "$group")

  if [[ ${#dirs[@]} -eq 0 ]]; then
    log_info "No $group tests under $SUBJECT_REL — skipping group."
    return 0
  fi

  if [[ "$PHPUNIT_MISSING" == "1" ]]; then
    log_warn "$group: not run — PHPUnit is not installed (external blocker, see above)."
    SKIPPED=$((SKIPPED + 1))
    SKIPPED_GROUPS+=("$group")
    printf '%s\t-\tskipped\t0\n' "$group" >> "$GROUPS_TSV"
    return 0
  fi

  if needs_selenium "$group"; then
    if ! selenium_ready; then
      log_warn "Selenium add-on not reachable — skipping FunctionalJavascript tests."
      log_warn "Install it with: ddev add-on get ddev/ddev-selenium-standalone-chrome && ddev restart"
      SELENIUM_NOTE="Selenium add-on not reachable; FunctionalJavascript tests skipped (external blocker)."
      SKIPPED=$((SKIPPED + 1))
      SKIPPED_GROUPS+=("$group")
      printf '%s\t-\tskipped\t0\n' "$group" >> "$GROUPS_TSV"
      return 0
    fi
  fi

  RAN=$((RAN + 1))
  local -a genv=()
  if [[ "$group" == "FunctionalJavascript" ]]; then genv=(${JS_ENV[@]+"${JS_ENV[@]}"}); else genv=(${NONJS_ENV[@]+"${NONJS_ENV[@]}"}); fi

  # One PHPUnit run per directory (the subject's, then each submodule's: PHPUnit
  # takes one path); the group's exit code is the first failing run's, an
  # unrunnable PHPUnit (126/127) winning, and its tests are every run's.
  local rc=0 executed=0 have_log=0 parsed junit path one out i=0 n cdirs=""
  for path in "${dirs[@]}"; do
    i=$((i + 1))
    log_step "Running $group tests ($path)"
    # Assemble the full command. PHPUnit's own exit code drives pass/fail; we do
    # not redirect or swallow its output. --log-junit only adds the per-test file.
    junit="$JUNIT_REL/junit-$$-$group-$i.xml"
    rm -f "$DRUPAL_ROOT/$junit" 2>/dev/null || true
    local -a cmd=(${RUNNER[@]+"${RUNNER[@]}"} ${genv[@]+"${genv[@]}"} ${COVERAGE_ENV[@]+"${COVERAGE_ENV[@]}"} "${PHPUNIT[@]}" --log-junit "$RUN_ROOT$junit" ${COVERAGE_ARGS[@]+"${COVERAGE_ARGS[@]}"} ${FILTER_ARGS[@]+"${FILTER_ARGS[@]}"} "$path")

    # Temporarily relax errexit around the test run so a failing group does not
    # abort the script before we summarise it. Through DDEV, `ddev exec`'s red
    # "Failed to execute command ...: exit status N" line is dropped: the group
    # verdict below always reports PHPUnit's exit code.
    one=0; out=""
    [[ "$KEEP_OUT" == "1" ]] && out="$(mktemp "${TMPDIR:-/tmp}/drupilot-phpunit.XXXXXX")"
    if [[ -n "$out" && ${#RUNNER[@]} -gt 0 ]]; then
      { run_dropping_ddev_failure_line "${cmd[@]}" | tee "$out"; } || one=$?
    elif [[ -n "$out" ]]; then
      { "${cmd[@]}" | tee "$out"; } || one=$?
    elif [[ ${#RUNNER[@]} -gt 0 ]]; then
      run_dropping_ddev_failure_line "${cmd[@]}" || one=$?
    else
      set +e
      "${cmd[@]}"
      one=$?
      set -e
    fi
    [[ -f "$DRUPAL_ROOT/$junit" ]] && have_log=1
    parsed="$(parse_junit "$group" "$DRUPAL_ROOT/$junit")"
    if [[ "$one" -eq 1 && -n "$out" ]] && deprecations_only "$out" "$parsed"; then
      log_warn "PHPUnit exited 1 only for the deprecation notices above: every test passed."
      one=0
    fi
    [[ -z "$out" ]] || rm -f "$out"
    if [[ "$one" -eq 126 || "$one" -eq 127 ]]; then rc="$one"
    elif [[ "$one" -ne 0 && "$rc" -eq 0 ]]; then rc="$one"; fi

    n=0
    if [[ -n "$parsed" ]]; then
      printf '%s\n' "$parsed" >> "$TESTS_TSV"
      n="$(printf '%s\n' "$parsed" | grep -c . || true)"
      executed=$((executed + n))
    fi
    # A directory whose PHPUnit failed without any test result crashed (126/127
    # is PHPUnit not executable: an environment blocker, never a crash): kept
    # apart, so a crash next to a directory that ran is never hidden.
    if [[ "$one" -ne 0 && "$one" -ne 126 && "$one" -ne 127 && "$n" -eq 0 ]]; then cdirs="${cdirs:+$cdirs,}${path#"$SUBJECT_REL"/}"; fi
    rm -f "$DRUPAL_ROOT/$junit" 2>/dev/null || true
  done
  junit="$JUNIT_REL/junit-$$-$group-*.xml"
  EXECUTED=$((EXECUTED + executed))

  local gstatus
  if [[ "$rc" -eq 0 && "$have_log" == "0" ]]; then
    # PHPUnit passed but left no JUnit log (e.g. the artifacts dir is not
    # writable in the container): keep the exit-code verdict, without per-test data.
    log_ok "$group: passed (no per-test results: PHPUnit wrote no JUnit log to $junit)"
    PASSED=$((PASSED + 1))
    gstatus="passed"
  elif [[ "$rc" -eq 0 && "$executed" -eq 0 ]]; then
    # PHPUnit exits 0 on "No tests executed!" (e.g. a --filter that matches
    # nothing in this group): that proves nothing, so it is not a pass.
    RAN=$((RAN - 1)); EMPTY=$((EMPTY + 1)); EMPTY_GROUPS+=("$group")
    log_warn "$group: no test was executed${FILTER:+ (--filter '$FILTER' matched nothing here)} — not counted as passed."
    gstatus="empty"
  elif [[ "$rc" -eq 0 ]]; then
    log_ok "$group: passed ($executed test(s))"
    PASSED=$((PASSED + 1))
    gstatus="passed"
  elif [[ "$rc" -eq 126 || "$rc" -eq 127 ]]; then
    # The runner could not execute PHPUnit at all (not found / not executable):
    # an environment blocker, not a behavioral failure — never a regression.
    RAN=$((RAN - 1)); ENV_BLOCKED=1
    log_err "$group: PHPUnit could not be executed (exit $rc) — environment blocker, not a test failure."
    [[ -n "$BLOCKED_REASON" ]] || BLOCKED_REASON="PHPUnit could not be executed (exit $rc): check vendor/bin/phpunit inside the DDEV web container (drupal/core-dev: $(core_dev_requirement "$DRUPAL_ROOT"))."
    SKIPPED=$((SKIPPED + 1))
    SKIPPED_GROUPS+=("$group")
    gstatus="blocked"
  elif [[ "$executed" -gt 0 ]] && env_failure_only "$group"; then
    # Every test stopped at Drupal's own check of the test environment: none
    # ran, so this says nothing about the module, and a baseline of it would
    # call every later regression pre-existing.
    RAN=$((RAN - 1)); ENV_BLOCKED=1; EXECUTED=$((EXECUTED - executed))
    log_err "$group: no test could start — the environment has no SIMPLETEST_DB or SIMPLETEST_BASE_URL. Not a test failure."
    [[ -n "$BLOCKED_REASON" ]] || BLOCKED_REASON="The test environment has no SIMPLETEST_DB or SIMPLETEST_BASE_URL: run /drupilot-setup, or set them in web/core/phpunit.xml."
    awk -F '\t' -v g="$group" '$1 != g' "$TESTS_TSV" > "$TESTS_TSV.keep" && mv "$TESTS_TSV.keep" "$TESTS_TSV"
    executed=0
    SKIPPED=$((SKIPPED + 1))
    SKIPPED_GROUPS+=("$group")
    gstatus="blocked"
  else
    log_err "$group: FAILED (phpunit exit $rc) — see the output above"
    FAILED=$((FAILED + 1))
    FAILED_GROUPS+=("$group")
    gstatus="failed"
    # No per-test result at all: PHPUnit died before writing its log.
    [[ "$executed" -eq 0 ]] && gstatus="crashed"
  fi
  # crashed_dirs (subject-relative), in a group of several directories only (a
  # one-directory group keeps the group-level verdict), never for a blocked one.
  [[ ${#dirs[@]} -gt 1 && "$gstatus" != "blocked" ]] || cdirs=""
  printf '%s\t%s\t%s\t%s\t%s\n' "$group" "$rc" "$gstatus" "$executed" "$cdirs" >> "$GROUPS_TSV"
  return 0
}

if [[ -n "$LEG_BLOCK" ]]; then
  # The leg's PHP is missing: every group with tests is blocked, none runs.
  for g in "${TEST_GROUPS[@]}"; do
    if group_has_tests "$g"; then
      SKIPPED=$((SKIPPED + 1)); SKIPPED_GROUPS+=("$g")
      printf '%s\t\tblocked\t0\n' "$g" >> "$GROUPS_TSV"
    fi
  done
  ENV_BLOCKED=1; BLOCKED_REASON="$LEG_BLOCK"
  log_err "Test leg PHP_LOW blocked: $LEG_BLOCK."
else
  for g in "${TEST_GROUPS[@]}"; do
    run_group "$g"
  done
fi
[[ -z "$BLOCKED_REASON" && -n "$SELENIUM_NOTE" ]] && BLOCKED_REASON="$SELENIUM_NOTE"

# A Kernel or Functional test that dies before its tearDown (a module that
# cannot be installed yet, as in a pre-port baseline) leaves its prefixed
# tables in the test database, often the site's own, and its directory under
# sites/simpletest. Core's run-tests.sh --clean removes them, and only them.
if [[ "$FAILED" -gt 0 && ${#RUNNER[@]} -gt 0 && -f "$DRUPAL_ROOT/web/core/scripts/run-tests.sh" ]]; then
  # shellcheck disable=SC2016  # expanded in the container
  if ( cd "$DRUPAL_ROOT" && "${RUNNER[@]}" ${NONJS_ENV[@]+"${NONJS_ENV[@]}"} sh -c '[ -n "$SIMPLETEST_DB" ] && php web/core/scripts/run-tests.sh --dburl "$SIMPLETEST_DB" --clean' < /dev/null > /dev/null 2>&1 ); then
    log_info "Removed what the failed tests left in the test database (core's run-tests.sh --clean)."
  fi
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
hr
log_plain "PHPUnit summary for $(subject_machine_name "$SUBJECT" 2>/dev/null || basename "$SUBJECT"):"
log_plain "  groups run: $RAN   passed: $PASSED   failed: $FAILED   skipped: $SKIPPED   empty: $EMPTY   tests executed: $EXECUTED"
if [[ "$SKIPPED" -gt 0 ]]; then
  log_warn "Skipped (documented, not silenced): ${SKIPPED_GROUPS[*]}"
fi
if [[ "$EMPTY" -gt 0 ]]; then
  log_warn "Executed no test (not counted as passed): ${EMPTY_GROUPS[*]}"
fi

# Persist a machine-readable record so /drupilot-status and the flow read the
# outcome (and any documented skip) without re-running — a deterministic record.
#
# preservation: the behavior-preservation gate verdict drupilot reports honestly:
#   verified              -> every applicable group ran and passed (nothing skipped).
#   verified-partial      -> the groups that ran passed, but some were skipped (an
#                            external blocker), so part of the behavior is unproven.
#   regression            -> at least one group failed (a production-code defect
#                            to fix in code, never a test relaxed to fake green).
#                            With a baseline: a test that passed in the baseline
#                            (or that the baseline never ran) fails now.
#   not-verified-unbaselined -> tests fail, no test regressed, but some failing
#                            tests were never meaningfully run by the baseline
#                            (`baseline.not_baselined`: its group crashed, or the
#                            un-ported module could not even be installed then).
#                            Their failures may be regressions or not: neither
#                            pre-existing nor verified. Exit 3.
#   pre-existing-failures -> tests fail, but every failing test already failed in
#                            the pre-port baseline (test-baseline.json) and nothing
#                            that passed before fails now. The port introduced no
#                            regression the suite can see, but the pre-existing
#                            failures prove nothing either way: they are listed in
#                            `baseline.pre_existing`, never hidden.
#   not-verified-blocked  -> tests exist but none could run (e.g. Selenium absent,
#                            PHPUnit/drupal-core-dev not installed); see blocked_reason.
#   not-verified-no-tests -> no test exists in the selected --type scope, so
#                            preservation cannot be proven (drupilot never fabricates
#                            tests in Phase 1). subject_has_tests tells whether the
#                            subject ships tests in OTHER groups (a narrower --type)
#                            or none at all.
# tests lists every executed test ({group, id, status, message}); group_results
# the per-group outcome (passed/failed/crashed/empty/skipped/blocked).
# lenient lists the dependencies composer-drupal-lenient let install on the
# test-bed (lenient_packages; DRUPILOT_LENIENT_DEPS): the run used them, so a
# green verdict does not show they support the core. It never changes
# preservation (AR-28, CC-14).
# negative_controls carries the summary of negative-control.sh's records (or
# null): the proof that new tests can fail, kept next to the verdict; when each
# control ran is under meta.negative_controls (AR-13: no timestamp in it).
# digest_algo names the subject_digest algorithm (subject_digest_algo).
# coverage records only what was actually collected (requested + the HTML path);
# a percentage is NOT computed in Phase 1, so the field stays honest about that.
if ! have_cmd jq; then
  log_warn "jq not found: the run is not recorded (last-test.json / baseline untouched)."
else
  RUN_STATUS="passed"
  [[ "$FAILED" -gt 0 ]] && RUN_STATUS="failed"
  [[ "$RAN" -eq 0 && "$FAILED" -eq 0 ]] && RUN_STATUS="none-run"

  PRESERVATION="verified"
  if [[ "$FAILED" -gt 0 ]]; then
    PRESERVATION="regression"
  elif [[ "$RAN" -eq 0 ]]; then
    [[ "$SKIPPED" -gt 0 ]] && PRESERVATION="not-verified-blocked" || PRESERVATION="not-verified-no-tests"
  elif [[ "$SKIPPED" -gt 0 ]]; then
    # Some groups passed, but others were skipped (an external blocker), so the
    # green is only partial — never report a full 'verified' over a skip.
    PRESERVATION="verified-partial"
  fi

  COV_REQUESTED="false"; COV_HTML_PATH=""
  if [[ "$COVERAGE" == "1" ]]; then
    COV_REQUESTED="true"
    # No driver: nothing was collected, so no HTML path is recorded.
    if [[ "$COV_DRIVER" == "none" ]]; then COV_HTML_PATH=""
    elif [[ ${#RUNNER[@]} -gt 0 ]]; then COV_HTML_PATH="$DRUPAL_ROOT/${COV_HTML_REL:-}"; else COV_HTML_PATH="${COV_HTML_DIR:-}"; fi
  fi

  if ! jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t")
      | {group: .[0], id: .[1], status: .[2],
         message: (if (.[2] == "fail" or .[2] == "error") and ((.[3] // "") != "") then .[3] else null end)})' \
      "$TESTS_TSV" > "$TESTS_JSON_FILE" 2>/dev/null; then
    log_warn "Could not parse the per-test results: the record lists no individual test."
    echo '[]' > "$TESTS_JSON_FILE"
  fi
  GROUPRES_JSON="$(jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t")
      | {group: .[0], rc: (.[1] | tonumber? // null), status: .[2], executed: (.[3] | tonumber? // 0)}
        + (if (.[4] // "") != "" then {crashed_dirs: (.[4] | split(","))} else {} end))' \
      "$GROUPS_TSV" 2>/dev/null || echo '[]')"
  DIGEST="$(subject_digest "$SUBJECT")"
  GIT_HEAD="$(git -C "$SUBJECT" rev-parse HEAD 2>/dev/null || true)"
  NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

  # Baseline comparison (N6): classify each failure against the pre-port run.
  BASELINE_JSON="null"
  if [[ -z "$BASELINE_MODE" && "$USE_BASELINE" == "1" && -r "$BASELINE_FILE" ]] \
     && jq -e '(.tests | type) == "array"' "$BASELINE_FILE" >/dev/null 2>&1; then
    BASELINE_JSON="$(jq -c -n --slurpfile b "$BASELINE_FILE" --slurpfile curf "$TESTS_JSON_FILE" --argjson cg "$GROUPRES_JSON" \
        --arg file "$BASELINE_FILE" --arg digest "$DIGEST" --arg mn "$(subject_machine_name "$SUBJECT" 2>/dev/null || true)" '
      def bad: .status == "fail" or .status == "error";
      # The baseline failure was the environment refusing the un-ported
      # extension (install-time), not the behavior under test.
      def env_fail: ((.message // "") | test("Unable to install (modules|themes)|incompatible with this version of Drupal core|MissingDependencyException|Missing dependency"; "i"));
      $curf[0] as $cur
      | $b[0] as $base
      | (reduce ($base.tests // [])[] as $t ({}; .[$t.id] = $t)) as $bm
      | (reduce ($base.group_results // [])[] as $g ({}; .[$g.group] = $g.status)) as $bgs
      # The directories of a group that crashed in the baseline while another
      # one ran (submodule tests, one PHPUnit run per directory), and whether a
      # test belongs to one: its class is in the namespace Drupal\Tests\<ext>\
      # of the extension that holds the directory (the subject for tests/src).
      | (reduce ($base.group_results // [])[] as $g ({}; .[$g.group] = ($g.crashed_dirs // []))) as $bcd
      | def dir_ext($d): if ($d | startswith("tests/")) then $mn else ($d | split("/tests/src/")[0] | split("/") | last) end;
        def in_crashed($t): any(($bcd[$t.group] // [])[]; . as $d | ($t.id | startswith("Drupal\\Tests\\" + dir_ext($d) + "\\")));
        [ $cur[] | select(bad) | . as $t | ($bm[$t.id]) as $p
          | if $p == null then
              (if $bgs[$t.group] == "crashed" or in_crashed($t)
               then {id: $t.id, group: $t.group, class: "not-baselined", basis: "baseline-group-crashed", now: $t.message}
               else {id: $t.id, group: $t.group, class: "regression", basis: "not-in-baseline", now: $t.message} end)
            elif ($p | bad) and ($p | env_fail) then
              {id: $t.id, group: $t.group, class: "not-baselined", basis: "baseline-not-installable",
               message_changed: (($p.message // "") != ($t.message // "")), before: $p.message, now: $t.message}
            elif ($p | bad) then
              {id: $t.id, group: $t.group, class: "pre-existing", basis: "test",
               message_changed: (($p.message // "") != ($t.message // "")), before: $p.message, now: $t.message}
            else {id: $t.id, group: $t.group, class: "regression", basis: "passed-before", now: $t.message} end ] as $cls
      | [ $cg[] | select(.status == "failed" or .status == "crashed") | .group as $g
          | select([ $cur[] | select(.group == $g) | select(bad) ] | length == 0)
          # (A crashed directory explains the failure: its own item below.)
          | select((.crashed_dirs // []) | length == 0)
          | if $bgs[$g] == "crashed"
            then {id: null, group: $g, class: "not-baselined", basis: "group-\(.status)-baseline-crashed"}
            elif $bgs[$g] == "failed"
            then {id: null, group: $g, class: "pre-existing", basis: "group-\(.status)"}
            else {id: null, group: $g, class: "regression", basis: "group-\(.status)"} end ] as $grp
      # A directory that crashed now while its group ran elsewhere: a
      # regression, unless the baseline never ran it (whole group or that
      # directory crashed there too).
      | [ $cg[] | .group as $g | (.crashed_dirs // [])[] as $d
          | if $bgs[$g] == "crashed" or (($bcd[$g] // []) | index($d)) != null
            then {id: null, group: $g, dir: $d, class: "not-baselined", basis: "dir-crashed-baseline-crashed"}
            else {id: null, group: $g, dir: $d, class: "regression", basis: "dir-crashed"} end ] as $dirs
      | ($cls + $grp + $dirs) as $all
      | {file: $file, source: ($base.source // "run"), taken_at: ($base.taken_at // null),
         type: ($base.type // null), filter: ($base.filter // null),
         same_code: (($base.subject_digest // "") != "" and $base.subject_digest == $digest),
         regressions: [ $all[] | select(.class == "regression") | del(.class) ],
         not_baselined: [ $all[] | select(.class == "not-baselined") | del(.class) ],
         pre_existing: [ $all[] | select(.class == "pre-existing") | del(.class) ],
         fixed: [ $cur[] | select(.status == "pass") | .id as $i | select(($bm[$i] // {status: "pass"}) | bad) | $i ]}' \
        2>/dev/null || echo null)"
    if [[ "$BASELINE_JSON" != "null" && -n "$BASELINE_JSON" ]]; then
      printf '%s\n' "$BASELINE_JSON" > "$BASELINE_JSON_FILE"
      N_REG="$(printf '%s' "$BASELINE_JSON" | jq '.regressions | length')"
      N_PRE="$(printf '%s' "$BASELINE_JSON" | jq '.pre_existing | length')"
      N_FIX="$(printf '%s' "$BASELINE_JSON" | jq '.fixed | length')"
      N_NOB="$(printf '%s' "$BASELINE_JSON" | jq '.not_baselined | length')"
      log_info "Compared with the baseline ($(printf '%s' "$BASELINE_JSON" | jq -r '.taken_at // "?"')): $N_REG regression(s), $N_NOB not baselined, $N_PRE pre-existing failure(s), $N_FIX fixed."
      if [[ "$(printf '%s' "$BASELINE_JSON" | jq -r '.same_code')" == "true" ]]; then
        log_warn "The baseline was taken on the current code: it cannot tell what the port changed (take it with --baseline BEFORE porting)."
      fi
      if [[ "$FAILED" -gt 0 && "$N_REG" -eq 0 && "$N_NOB" -gt 0 ]]; then
        PRESERVATION="not-verified-unbaselined"
        log_warn "$N_NOB failing test(s) were never meaningfully run by the baseline (their group crashed, or the un-ported module could not be installed): they may be regressions, so preservation is NOT verified."
        printf '%s' "$BASELINE_JSON" | jq -r '.not_baselined[] | "  not baselined: \(.id // ("group " + .group + (if .dir then ", directory " + .dir else "" end))) (\(.basis))" + (if (.now // "") != "" then " — now: \(.now)" else "" end)' >&2
      elif [[ "$FAILED" -gt 0 && "$N_REG" -eq 0 ]]; then
        PRESERVATION="pre-existing-failures"
        log_warn "Every failing test already failed in the baseline (pre-existing): no regression, but the suite is not green."
      fi
      [[ "$N_REG" -gt 0 ]] && printf '%s' "$BASELINE_JSON" | jq -r '.regressions[] | "  regression: \(.id // ("group " + .group + (if .dir then ", directory " + .dir else "" end))) (\(.basis))"' >&2
    else
      BASELINE_JSON="null"
      log_warn "Could not compare with the baseline $BASELINE_FILE (unreadable): verdict computed without it."
    fi
  fi

  RECORD_JSON="$(jq -n -c \
    --arg type "$TYPE" --arg status "$RUN_STATUS" --arg preservation "$PRESERVATION" \
    --arg filter "$FILTER" --arg at "$NOW" --arg digest "$DIGEST" --arg head "$GIT_HEAD" \
    --argjson ran "$RAN" --argjson passed "$PASSED" \
    --argjson failed "$FAILED" --argjson skipped "$SKIPPED" \
    --argjson empty "$EMPTY" --argjson executed "$EXECUTED" \
    --argjson failed_groups "$(arr_to_json ${FAILED_GROUPS[@]+"${FAILED_GROUPS[@]}"})" \
    --argjson skipped_groups "$(arr_to_json ${SKIPPED_GROUPS[@]+"${SKIPPED_GROUPS[@]}"})" \
    --argjson empty_groups "$(arr_to_json ${EMPTY_GROUPS[@]+"${EMPTY_GROUPS[@]}"})" \
    --arg js_skipped_reason "$SELENIUM_NOTE" \
    --arg blocked_reason "$BLOCKED_REASON" \
    --argjson subject_has_tests "$SUBJECT_HAS_TESTS" \
    --argjson groups_with_tests "$(arr_to_json ${GROUPS_WITH_TESTS[@]+"${GROUPS_WITH_TESTS[@]}"})" \
    --argjson cov_requested "$COV_REQUESTED" --arg cov_html "$COV_HTML_PATH" \
    --argjson group_results "$GROUPRES_JSON" --slurpfile testsf "$TESTS_JSON_FILE" \
    --slurpfile baselinef "$BASELINE_JSON_FILE" \
    --argjson negative_controls "$(negative_controls_summary "$SUBJECT")" \
    --argjson lenient "$(lenient_packages "$DRUPAL_ROOT")" \
    --argjson nc_times "$(negative_controls_times "$SUBJECT")" --argjson da "$(subject_digest_algo)" \
    '{type:$type, status:$status, preservation:$preservation,
      ran:$ran, passed:$passed, failed:$failed,
      skipped:$skipped, failed_groups:$failed_groups, skipped_groups:$skipped_groups,
      empty:$empty, empty_groups:$empty_groups, executed:$executed,
      js_skipped_reason: ($js_skipped_reason | select(. != "") // null),
      blocked_reason: ($blocked_reason | select(. != "") // null),
      subject_has_tests:$subject_has_tests, groups_with_tests:$groups_with_tests,
      coverage: {requested:$cov_requested, html: ($cov_html | select(. != "") // null), percent: null},
      filter: ($filter | select(. != "") // null), recorded_at:$at,
      subject_digest: ($digest | select(. != "") // null), digest_algo:$da,
      git_head: ($head | select(. != "") // null),
      baseline: ($baselinef[0] // null), negative_controls:$negative_controls, lenient:$lenient,
      group_results:$group_results, tests: ($testsf[0] // []),
      meta: {negative_controls:$nc_times}}' 2>/dev/null || true)"
  if [[ -z "$RECORD_JSON" ]]; then
    # Never fall through silently: an empty record would leave last-test.json
    # stale and write an empty baseline / result file.
    log_err "Could not build the run record (jq failed): last-test.json, the baseline and --result-file are NOT updated."
    [[ "$BASELINE_MODE" == "run" ]] && exit 1
    RECORD_FAILED=1
  fi

  if [[ -n "$RESULT_FILE" && -n "$RECORD_JSON" ]]; then
    printf '%s\n' "$RECORD_JSON" > "$RESULT_FILE" 2>/dev/null || log_warn "Could not write --result-file $RESULT_FILE"
  fi

  if [[ "$BASELINE_MODE" == "run" ]]; then
    if [[ "$RAN" -eq 0 && "$FAILED" -eq 0 ]]; then
      log_err "No test executed, so no baseline was recorded${BLOCKED_REASON:+: $BLOCKED_REASON}."
      [[ "$ENV_BLOCKED" == "1" ]] && exit 2
      exit 1
    fi
    # A baseline of this same code on an older core (taken before the site's
    # core update) says what the module did there: a run on the new core would
    # call what the update broke pre-existing.
    _bcv="$(drupal_core_version "$DRUPAL_ROOT" 2>/dev/null || true)"
    _bold="$(jq -r --arg d "$DIGEST" 'select((.subject_digest // "") == $d and $d != "") | .core_version // empty' "$BASELINE_FILE" 2>/dev/null || true)"
    if [[ -n "$_bold" && -n "$_bcv" && "$_bold" != "$_bcv" ]] && version_ge "$_bcv" "$_bold"; then
      log_ok "Kept the baseline taken on Drupal $_bold, before the core update to $_bcv: $BASELINE_FILE (delete it to take a new one)."
      exit 0
    fi
    printf '%s' "$RECORD_JSON" | jq --arg cv "$_bcv" '{source:"run", core_version: ($cv | select(. != "") // null), taken_at:.recorded_at, recorded_at, subject_digest, digest_algo, git_head,
        type, filter, status, ran, passed, failed, skipped, executed, group_results, tests}' \
      > "$BASELINE_FILE.tmp" && mv "$BASELINE_FILE.tmp" "$BASELINE_FILE"
    log_ok "Baseline recorded: $BASELINE_FILE ($EXECUTED test(s); $(printf '%s' "$RECORD_JSON" | jq '[.tests[] | select(.status == "fail" or .status == "error")] | length') failing before the port$(printf '%s' "$RECORD_JSON" | jq -r '[.group_results[]? | select(.status == "crashed") | .group] | if length > 0 then "; crashed, with no result per test: " + join(", ") else "" end'))."
    [[ "$SKIPPED" -gt 0 ]] && log_warn "Groups skipped in the baseline (${SKIPPED_GROUPS[*]}): their failures after the port cannot be shown to pre-exist."
    _nb_env="$(printf '%s' "$RECORD_JSON" | jq '[.tests[] | select(.status == "fail" or .status == "error") | select((.message // "") | test("Unable to install (modules|themes)|incompatible with this version of Drupal core|MissingDependencyException|Missing dependency"; "i"))] | length' 2>/dev/null || echo 0)"
    _nb_crash="$(printf '%s' "$RECORD_JSON" | jq -r '[.group_results[] | select(.status == "crashed") | .group] | join(" ")' 2>/dev/null || true)"
    [[ "${_nb_env:-0}" -gt 0 ]] && log_warn "$_nb_env baseline test(s) failed because the un-ported module could not be installed on this core: they never exercised its behavior, so a failure there after the port is reported as not-baselined, never pre-existing."
    [[ -n "$_nb_crash" ]] && log_warn "Groups that crashed in the baseline ($_nb_crash): a failure there after the port is reported as not-baselined, never pre-existing."
    log_info "last-test.json is untouched. Later runs compare every failure with this baseline (--no-baseline to ignore it)."
    exit 0
  fi

  if [[ "$RECORD" == "1" && -n "$RECORD_JSON" ]]; then
    # The legs (T-M5-11): each leg's own summary under legs.<LEG>; the
    # top-level preservation is their aggregate, with the 0.9 values only
    # (CC-14). A CURRENT run is the record itself, keeping a PHP_LOW leg of
    # the same sources; a PHP_LOW run only adds its leg to the record there.
    LEGS_JQ='
      # A leg as the record keeps it (its time is under meta.legs).
      def summary($leg; $core; $php):
        {leg: $leg, core: (if $core == "" then null else $core end), php: (if $php == "" then null else $php end),
         type, filter, preservation, status, ran, passed, failed, skipped, executed, failed_groups, skipped_groups,
         blocked_reason, subject_digest, digest_algo,
         groups: [(.group_results // [])[] | .group],
         tests_failed: [(.tests // [])[] | select(.status == "fail" or .status == "error") | .id],
         baseline: (if (.baseline | type) == "object"
                    then {regressions: [(.baseline.regressions // [])[] | (.id // ("group " + .group + (if .dir then ", directory " + .dir else "" end)))],
                          not_baselined: [(.baseline.not_baselined // [])[] | (.id // ("group " + .group + (if .dir then ", directory " + .dir else "" end)))],
                          pre_existing: [(.baseline.pre_existing // [])[] | (.id // ("group " + .group + (if .dir then ", directory " + .dir else "" end)))]}
                    else null end)};
      def rank: {"verified": 0, "not-verified-no-tests": 1, "verified-partial": 2, "pre-existing-failures": 3,
                 "not-verified-blocked": 4, "not-verified-unbaselined": 5, "regression": 6}[.] // 0;
      # What a PHP_LOW leg adds: a blocked, stale or narrowed leg is at most
      # verified-partial; a leg with nothing to run adds nothing.
      def narrowed($l): (($l.type // "all") != "all") or (($l.filter // null) != null);
      def lowv($l):
        if $l == null then null
        elif ($l.stale // false) or $l.preservation == "not-verified-blocked" then "verified-partial"
        elif ($l.preservation | IN("verified", "not-verified-no-tests")) and narrowed($l) then "verified-partial"
        elif $l.preservation == "not-verified-no-tests" then "verified"
        else $l.preservation end;
      # The aggregate: the stronger of the CURRENT verdict and the PHP_LOW one
      # (a leg that ran nothing never makes a CURRENT run that ran nothing
      # look partially verified).
      def agg($cur; $l): lowv($l) as $lv
        | if $lv == null or ($lv | rank) <= ($cur | rank) then $cur
          elif $lv == "verified-partial" and ($cur | IN("not-verified-no-tests", "not-verified-blocked")) then $cur
          else $lv end;
      # A red aggregate is a failed record, whatever the CURRENT run gave.
      def agg_status($st; $p): if ($p | IN("regression", "pre-existing-failures", "not-verified-unbaselined")) then "failed" else $st end;'
    if [[ "$LEG" == "CURRENT" ]]; then
      LAST_FILE="$STATE_DIR/last-test.json"; [[ -r "$LAST_FILE" ]] || LAST_FILE=/dev/null
      # The previous PHP_LOW leg stays while the plan still has that leg (the
      # same PHP): as it is on the same sources, marked stale on others.
      FINAL_JSON="$(printf '%s' "$RECORD_JSON" | jq -c --slurpfile last "$LAST_FILE" --arg planlow "$PLAN_LOW_PHP" "$LEGS_JQ"'
        . as $r
        | ($r | summary("CURRENT"; ""; "")) as $cur
        | (($last[0] // {}) | if type == "object" then . else {} end) as $l
        | ($l.legs.PHP_LOW // null | if type == "object" then . else null end) as $low
        | (if $low == null or $planlow == "" or ($low.php // "") != $planlow then null
           elif ($low.subject_digest // "") == ($r.subject_digest // "-") then $low
           else $low + {stale: true} end) as $keep
        | agg($r.preservation; $keep) as $p
        | $r + {legs: ({CURRENT: $cur} + (if $keep then {PHP_LOW: $keep} else {} end)),
                preservation: $p, status: agg_status($r.status; $p),
                meta: (($r.meta // {}) + (if $keep and ($l.meta.legs.PHP_LOW // null) != null
                                          then {legs: {PHP_LOW: $l.meta.legs.PHP_LOW}} else {} end))}' 2>/dev/null || true)"
      if [[ -z "$FINAL_JSON" ]]; then
        log_warn "Could not merge the test legs: last-test.json records this run alone (no PHP_LOW leg kept)."
        FINAL_JSON="$RECORD_JSON"
      fi
    else
      FINAL_JSON=""
      if [[ ! -r "$STATE_DIR/last-test.json" ]]; then
        log_warn "No CURRENT run is recorded yet (last-test.json): run the suite first, then the PHP_LOW leg. This leg is not recorded."
      elif [[ "$(jq -r '.subject_digest // empty' "$STATE_DIR/last-test.json" 2>/dev/null || true)" != "$DIGEST" ]]; then
        log_warn "The recorded CURRENT run is of other sources: run the suite (the CURRENT leg) on these sources first, then the PHP_LOW leg. This leg is not recorded."
      elif [[ ( "$TYPE" != "all" || -n "$FILTER" ) ]] \
           && jq -e --arg d "$DIGEST" '(.legs.PHP_LOW // null) as $l | $l != null and ($l.subject_digest // "") == $d
                and (($l.type // "all") == "all") and (($l.filter // null) == null) and (($l.stale // false) | not)' \
                "$STATE_DIR/last-test.json" > /dev/null 2>&1; then
        log_warn "A whole PHP_LOW leg of these sources is recorded: this narrowed run (--type $TYPE${FILTER:+, --filter $FILTER}) does not replace it. Run --type all --leg PHP_LOW to record the leg again."
      else
        FINAL_JSON="$(printf '%s' "$RECORD_JSON" | jq -c --slurpfile last "$STATE_DIR/last-test.json" \
            --arg core "$LEG_CORE" --arg php "$LEG_PHP" "$LEGS_JQ"'
          . as $r
          | ($r | summary("PHP_LOW"; $core; $php)) as $low
          | ($last[0] // null) as $l
          | if $l == null or ($l | type) != "object" then null
            else ($l.legs.CURRENT // ($l | summary("CURRENT"; ""; ""))) as $cur
                 | agg($cur.preservation; $low) as $p
                 | $l + {legs: (($l.legs // {}) + {CURRENT: $cur, PHP_LOW: $low}),
                         preservation: $p, status: agg_status($cur.status; $p),
                         meta: (($l.meta // {}) + {legs: ((($l.meta // {}).legs // {}) + {PHP_LOW: {recorded_at: $r.recorded_at}})})} end' 2>/dev/null || true)"
        if [[ -z "$FINAL_JSON" || "$FINAL_JSON" == "null" ]]; then
          log_err "Could not merge the PHP_LOW leg into last-test.json: it is not recorded."
          FINAL_JSON=""; RECORD_FAILED=1
        fi
      fi
    fi
    if [[ -n "$FINAL_JSON" ]]; then
      printf '%s\n' "$FINAL_JSON" > "$STATE_DIR/last-test.json" 2>/dev/null || true
      AGG="$(printf '%s' "$FINAL_JSON" | jq -r '.preservation')"
      [[ "$AGG" == "${PRESERVATION:-}" ]] || log_warn "Preservation across the test legs: $AGG (this $LEG run: $PRESERVATION; see legs in last-test.json)."
    else
      AGG="${PRESERVATION:-}"
    fi
    # A whole-suite CURRENT run (--type all, no --filter) that verified
    # preservation, across the legs, marks the subject's `tested` stage
    # (state.json); a partial run does not.
    if [[ "$LEG" == "CURRENT" && "$TYPE" == "all" && -z "$FILTER" ]]; then
      case "$AGG" in
        verified|verified-partial) phase_record "$SUBJECT" tested 2>/dev/null || true;;
      esac
    fi
    # Every recorded run refreshes the registry's test verdict (state.json),
    # so a red run after a green one is never shown as green.
    state_refresh "$SUBJECT" 2>/dev/null || true
  fi
fi

if [[ "$FAILED" -gt 0 ]]; then
  log_err "Failing groups: ${FAILED_GROUPS[*]}"
  if [[ "${PRESERVATION:-}" == "not-verified-unbaselined" ]]; then
    log_err "Tests did not pass; no test that passed before fails now, but the failures the baseline never meaningfully ran prove nothing either way (see above): fix them in the code or show they pre-exist."
  elif [[ "${PRESERVATION:-}" == "pre-existing-failures" ]]; then
    log_err "Tests did not pass, although every failure pre-exists the port (see the baseline comparison above). They stay documented, never hidden."
  else
    log_err "Tests did not pass. Review the output above and iterate — failures are never hidden."
  fi
  exit 3
fi

if [[ "$ENV_BLOCKED" == "1" ]]; then
  log_err "Test groups were blocked: $BLOCKED_REASON"
  log_err "Preservation is NOT verified for the blocked groups — fix the environment (see above) and re-run."
  exit 2
fi

if [[ "$RAN" -eq 0 ]]; then
  if [[ -n "$BLOCKED_REASON" ]]; then
    log_warn "No test groups were executed for --type '$TYPE': $BLOCKED_REASON"
  elif [[ "$EMPTY" -gt 0 ]]; then
    log_warn "No test was executed for --type '$TYPE'${FILTER:+ with --filter '$FILTER'}: nothing is verified."
  elif [[ "$SUBJECT_HAS_TESTS" == "true" ]]; then
    log_warn "No tests in the selected --type '$TYPE' scope (the subject has tests in other groups; try --type all)."
  else
    log_warn "No test groups were executed: the subject ships no PHPUnit tests."
  fi
  exit 0
fi

if [[ "$RECORD_FAILED" == "1" ]]; then
  log_err "The tests passed, but the run could not be recorded (see above)."
  exit 1
fi
log_ok "All executed test groups passed."
exit 0
