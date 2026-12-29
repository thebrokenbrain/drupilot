#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/analysis/run-rector.sh
# Run drupal-rector against a module/theme to find and (optionally) fix
# Drupal 9/10 -> Drupal 11 deprecations.
#
# Passes, in this order:
#   Pass 1 (always): the official, stable `palantirnet/drupal-rector`. A
#                    `rector.php` is ensured at the Drupal root (copied from
#                    vendor or the plugin template if missing). It targets the
#                    PHP floor L (ADR 0002, rector_php_bounds: the lowest PHP
#                    the core range core-strategy.sh recommends and the
#                    effective require.php admit, never above the PHP target):
#                    ->withPhpVersion() and the level sets stop at L.
#   Compat pass (when the window has a deprecation fix the main pass does
#                    not run, rector_compat_needed): `--config
#                    rector-compat.php` (templates/rector-compat.php.tmpl,
#                    ensured at the root like rector.php), only the PHP
#                    deprecation fixes whose output still runs on L (`Foo $x =
#                    NULL` -> `?Foo $x = NULL`): the plan's
#                    rector.compat_rules, checked against the installed
#                    Rector's rule audit (rector-rule-audit.sh, run when the
#                    lock holds none for it; ADR 0030). Errors and the dry-run
#                    record call it pass 3.
#   Pass 2 (--digests): the COMPLEMENTARY, AI-generated `dbuytaert/drupal-digests`
#                    rules, cloned at runtime into the plugin cache, staged
#                    under <root>/.drupilot/digests/<sha>/ and run with a
#                    filtered all.php (all.drupilot.php, T-M4-08, ADR 0026):
#                    without the rules the official pass already applies
#                    (03-R17: drupal-rector's docs/implemented-digests.yml at
#                    the installed version, fetched, cached and frozen in the
#                    lock as .digests.implemented_yml_sha256 / _ref; an entry
#                    counts when every class it names is registered in a set
#                    rector.php loads) and without the rules rejected for this
#                    module (digests-decisions.json, 05-R6: per rule, digests
#                    SHA and the subject's digest before the passes; record
#                    them with scripts/analysis/digests-decisions.sh). A rule
#                    file that does not open with <?php, or that `php -l` in
#                    the bed rejects, is left out on its own, so such a file
#                    no longer stops the other rules (lab L-1.0-D9); one that
#                    passes both checks and still fails when Rector loads it
#                    stops the pass (exit 4). A frozen
#                    yml that cannot be read again, an all.php drupilot cannot
#                    read whole, and an --apply on sources changed since the
#                    reviewed dry-run are digests errors (exit 4).
#
# Default is DRY-RUN (no files are modified). Use --apply to write changes.
#
# IMPORTANT (PROMPT 2.1.1) — the digests layer is unlicensed, AI-generated and
# targets the development edge (it may raise the effective core_version_requirement
# to 11.2+). Never apply it blindly. The mandated workflow is:
#     dry-run  ->  human review of the diff  ->  apply  ->  validate (phpstan + tests)
#
# Usage:
#   run-rector.sh --subject DIR [--apply] [--digests] [--digests-ref REF] [--config PATH]
#   run-rector.sh --attributes --subject DIR [convert-attributes.sh options]
#
# Options:
#   --subject DIR      Path to the module/theme to process (relative to the
#                      Drupal root or absolute). Required.
#   --apply            Actually write changes (default is --dry-run).
#   --auto             An autonomous run (as DRUPILOT_AUTONOMOUS=true): the
#                      digests verdicts an autonomous run recorded are replayed
#                      (a guided run asks again for them).
#   --digests          Run the complementary dbuytaert/drupal-digests pass after
#                      the official pass.
#   --digests-ref REF  Git ref (tag/branch/commit) of the digests repo to use
#                      (default: DRUPILOT_DIGESTS_REF, falling back to 'main').
#   --config PATH      Explicit Rector config for the complementary pass
#                      (overrides the cloned digests all.php). Implies --digests.
#                      Under DDEV, one outside the Drupal root is staged alone
#                      for the container: a config that loads files beside it
#                      must live under the root.
#   --json             Emit a JSON summary on STDOUT instead of the plain file
#                      list: {status, ok, errors, changed_files, files,
#                      pass1_files, compat_files, pass2_files, rules,
#                      digests_status, digests_sha, compat_status, php_floor,
#                      php_ceiling, runner, file_diffs} — pass1 = official,
#                      compat = the compat
#                      pass, pass2 = digests. Used for the reproducible verdict
#                      and the per-pass digests review. status is "ok",
#                      "error" (the official or the compat pass crashed: no
#                      verdict) or "partial" (only the digests pass crashed:
#                      the official result stands, ok stays true); errors is
#                      [{pass, exit_code, message}] (pass 1 official, 2
#                      digests, 3 compat — not the generated-rules "Pass 3"
#                      of /drupilot-port; 0 a DET-1 refusal: no pass ran); digests_status and compat_status
#                      are "off", "ok", "error" or "skipped". php_floor and
#                      php_ceiling are the L and U of the Rector configs. rules
#                      is the sorted list of Rector rule names Rector reported
#                      as applied (the short names of its JSON report's
#                      applied_rectors, every pass);
#                      rule_hits counts them per pass, {official: {Rule: n},
#                      compat: {Rule: n}, digests: {Rule: n}} (n = files the
#                      rule changed; the compat and digests keys only when that
#                      pass changed something). An
#                      --apply that changes files also keeps it in the
#                      subject's state dir (rector-rules.json: {tool,
#                      changed_files, files (root-relative, sorted),
#                      official_files (the official and compat passes),
#                      digests_files, port_base, digests_sha, rule_hits, meta:
#                      {generated_at, subject}}; the applying runs on one
#                      git base add up), the fallback
#                      port-report.sh / layer-report.sh read.
#                      digests_filter: {implemented_yml: {ref, sha256} | null,
#                      skipped_implemented (drupal-rector implements them in
#                      a set rector.php loads), implemented_not_loaded and
#                      config_only (kept: drupal-rector has them in a set this
#                      port does not load, or the yml names no class),
#                      rejected: [rules], broken: [{rule, file, reason:
#                      no-open-tag | php-lint |
#                      missing-class}] (left out: they cannot load),
#                      kept: n} and digests_review:
#                      {digests_sha, input_hash, rules: [{rule, files,
#                      verdict: accept | reject | pending}], rejected,
#                      pending: [rules]} (null without the digests pass, or
#                      when it did not finish: nothing to review); a dry-run
#                      keeps the review in its record for
#                      digests-decisions.sh. A verdict an autonomous run
#                      recorded counts only in an autonomous run.
#   --attributes       Run ONLY the optional annotation -> PHP 8 attribute pass
#                      instead of the official/digests passes: forwards every
#                      other argument to scripts/analysis/convert-attributes.sh
#                      (--subject, --apply, --json, --mode keep|strip,
#                      --raise-floor, --max-since X.Y, --floor X.Y, --types A,B;
#                      see its --help for the output and exit codes).
#   -h, --help         Show this help.
#
# Gate: `analyze` profile (git + jq + composer/php).
# Output: status/logging on STDERR; a plain list of changed files (or, with
#         --json, a JSON summary) on STDOUT.
#
# Every pass runs with Rector's JSON report (--output-format=json, no progress
# bar): its file_diffs, sorted by file, give the changed files and the applied
# rules, and the --json summary keeps them (file_diffs: [{pass, file,
# applied_rectors, diff}]) with the runner that produced them (runner:
# {runner: ddev|host, php_version, tool_version}). A person still reads each
# diff and its rules on STDERR. A Rector run only counts when it finished
# normally: exit 0 (no change / applied) or 2 (dry-run found changes) AND a
# JSON report with no error (rector_json_ok). A crash — a fatal error such as
# a config Rector cannot load, a PHP fatal, or per-file processing errors —
# is reported as
# status "error" with the error text and exit 3, never as "0 files would
# change". The file lists of a failed pass are partial at best. The compat
# pass runs on the same toolchain, so its crash counts as the official one's.
# After a crash of the official or the compat pass the passes after it are
# skipped. A crash of the digests pass
# alone is a problem of that third-party ruleset (e.g. a broken upstream
# commit), not of the toolchain: status "partial", digests_status "error",
# exit 4, and the official result is still reported. A digests SHA is frozen
# in the lockfile only after its pass finished normally, so a broken upstream
# commit is never pinned for the project.
#
# rector.php: written from templates/rector.php.tmpl when missing. An existing
# one is left untouched unless it uses the legacy API or was generated by an
# OLDER drupilot template (no current "drupilot-template-version" marker): then
# it is backed up to <root>/.drupilot/backups/ and regenerated, so the risky-rule
# skips (Form API callbacks -> closures, #[\Override], readonly, string casts,
# __sleep/__wakeup) reach projects set up before them. The same happens to an
# untouched render (its sha256 is the one kept in the root's lock, ADR 0019) for
# another plan, PHP floor or subject, and to a template-4 render nobody edited
# (rector_config_pristine) whose floor moved. Any other copy is kept, with a
# warning, and so is a template-6 render whose sha256 the lock no longer keeps
# (a cleared or moved lock); its sha256 is kept again while it equals the
# current render. A hand-written rector.php is never
# replaced; a warning is printed when it does not skip
# ArrayToFirstClassCallableRector or has no withPhpVersion(). rector-compat.php
# follows the same rules when the compat pass runs: written when missing,
# regenerated from an older marker, and regenerated when it is an untouched
# render (its sha256 kept in the lock, or rector_config_pristine) for another
# plan or subject, so a test-bed shared by several modules never runs the
# compat pass with the previous module's config. A kept copy whose
# withPaths() names a relative path that does not exist (Rector stops on it)
# gets a warning.
#
# Every pass runs with --clear-cache (Rector's cache is shared across configs,
# so a file another config cached as unchanged would otherwise be skipped). A
# dry-run records its per-pass counts (<state_dir>/rector-dryrun.json, with the
# subject digest and the rector.php / rector-compat.php checksum); an --apply on
# the same code and config that changes 0 files in a pass whose dry-run
# announced changes is an error (status "error" for the official and the compat
# pass, exit 3; "partial" for digests).
#
# Determinism (DET-1): with DRUPILOT_DETERMINISTIC on, Rector never falls back
# to the host for a root that has a DDEV project when the ddev CLI is there
# (DDEV not running: exit 3; a machine without ddev runs on the host by plan),
# and never runs a rector/rector or drupal-rector other than the version the
# lock pins (exit 3). The digests config, which lives in drupilot's cache on
# the host, is staged under <root>/.drupilot/digests/ so that pass runs in the
# bed too.
#
# Exit codes: 0 ok · 1 usage error · 2 gate (requirements, Drupal root,
# vendor/bin/rector or a source for rector.php missing) · 3 the official or the
# compat pass crashed or reported errors (toolchain/config broken, or a broken
# rector-compat.php; the diagnostic lists the
# installed vs known-good versions from config/toolchain-reference.json), or a
# DET-1 violation (an unplanned host run, a tool version the lock does not pin) ·
# 4 only the digests pass crashed or was refused (the official result stands;
# for a crash, --digests-ref <known-good commit> or
# DRUPILOT_USE_DIGESTS_RULES=false; a refusal names its own remedy: an
# implemented-digests.yml that cannot be read again, an all.php drupilot
# cannot read whole, or an --apply on sources or digests rules other than
# the ones the last dry-run reviewed).
# =============================================================================
set -euo pipefail

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SUBJECT=""
APPLY=0
USE_DIGESTS=0
DIGESTS_REF=""
DIGESTS_CONFIG=""
AS_JSON=0

usage() { print_usage "$0"; }

# --attributes: a separate pass with its own script (and CLI); the default
# official + digests passes are untouched.
for _a in "$@"; do
  if [[ "$_a" == "--attributes" ]]; then
    _fwd=()
    for _b in "$@"; do [[ "$_b" == "--attributes" ]] || _fwd+=("$_b"); done
    exec bash "$(dirname "${BASH_SOURCE[0]}")/convert-attributes.sh" "${_fwd[@]+"${_fwd[@]}"}"
  fi
done

DIGESTS_AUTO_FLAG=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --subject) SUBJECT="${2:-}"; shift 2;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --apply) APPLY=1; shift;;
    --auto) DIGESTS_AUTO_FLAG=1; shift;;
    --digests) USE_DIGESTS=1; shift;;
    --digests-ref) DIGESTS_REF="${2:-}"; USE_DIGESTS=1; shift 2;;
    --digests-ref=*) DIGESTS_REF="${1#*=}"; USE_DIGESTS=1; shift;;
    --config) DIGESTS_CONFIG="${2:-}"; USE_DIGESTS=1; shift 2;;
    --config=*) DIGESTS_CONFIG="${1#*=}"; USE_DIGESTS=1; shift;;
    --json) AS_JSON=1; shift;;
    -h|--help) usage; exit 0;;
    *) log_warn "Unknown argument: $1"; shift;;
  esac
done

[[ -n "$SUBJECT" ]] || die "Missing --subject DIR (the module/theme to process)." 1

# --- Gate: analyze --------------------------------------------------------
PREFLIGHT="$(plugin_root)/scripts/env/preflight.sh"
if ! bash "$PREFLIGHT" --profile analyze --quiet >/dev/null 2>&1; then
  log_err "The 'analyze' requirements are not satisfied; cannot run Rector."
  bash "$PREFLIGHT" --profile analyze >&2 || true
  exit 2
fi

# --- Locate the Drupal root and resolve the subject relative to it --------
DRUPAL_ROOT="$(find_drupal_root "$SUBJECT" 2>/dev/null || find_drupal_root "$PWD" 2>/dev/null || true)"
[[ -n "$DRUPAL_ROOT" ]] || die "Could not locate a Drupal root (web/core or .ddev/config.yaml) from '$SUBJECT'. Run /drupilot-setup first." 2

# Absolute subject path (so we can re-express it relative to the Drupal root).
SUBJECT_ABS="$(cd "$SUBJECT" 2>/dev/null && pwd || true)"
if [[ -z "$SUBJECT_ABS" ]]; then
  # Maybe it was given relative to the Drupal root already.
  SUBJECT_ABS="$(cd "$DRUPAL_ROOT/$SUBJECT" 2>/dev/null && pwd || true)"
fi
[[ -n "$SUBJECT_ABS" && -d "$SUBJECT_ABS" ]] || die "Subject directory not found: '$SUBJECT'." 1
usage_mark "$SUBJECT_ABS"   # port-cost.sh

# Path relative to the Drupal root (works identically on host and inside DDEV).
case "$SUBJECT_ABS" in
  "$DRUPAL_ROOT"/*) SUBJECT_REL="${SUBJECT_ABS#"$DRUPAL_ROOT"/}";;
  "$DRUPAL_ROOT")   SUBJECT_REL=".";;
  *) log_err "Subject '$SUBJECT_ABS' is outside the Drupal root '$DRUPAL_ROOT'."
     log_plain "Rector runs relative to the Drupal root, so the subject must live under it."
     log_plain "Place it with: scripts/env/place-subject.sh --subject '$SUBJECT_ABS'"
     log_plain "(or re-run /drupilot-setup, which resolves the test-bed and places it for you)."
     die "Subject is outside the Drupal root." 1;;
esac

cd "$DRUPAL_ROOT"
export DRUPILOT_PROJECT_DIR="$DRUPAL_ROOT"  # so the lockfile lands in this project's state dir
# A configured but stopped DDEV project is started explicitly (drupal_runner
# itself never starts one); without DDEV the host toolchain is used.
ddev_ensure_running_or_host "$DRUPAL_ROOT" rector \
  || die "Could not start the DDEV project at $DRUPAL_ROOT, and there is no host vendor/bin/rector to fall back to." 1
RUNNER="$(drupal_runner "$DRUPAL_ROOT")"   # "ddev exec" when DDEV is up, else ""
# DET-1: in deterministic mode the toolchain runs where the plan put it, at the
# versions the lock pins.
_det1="$(DET1_RUNNER="$RUNNER" det1_message "$DRUPAL_ROOT" Rector rector/rector palantirnet/drupal-rector)"
if [[ -n "$_det1" ]]; then
  # The documented exit-3 shape on STDOUT for a --json caller, never empty.
  if [[ "$AS_JSON" == "1" ]] && have_cmd jq; then
    jq -n -c --arg m "$_det1" --argjson prov "$(tool_provenance "$DRUPAL_ROOT" "$RUNNER" rector/rector)" --argjson dg "$([[ "$USE_DIGESTS" == "1" ]] && echo true || echo false)" --argjson ap "$([[ "$APPLY" == "1" ]] && echo true || echo false)" \
      '{tool: "rector", status: "error", ok: false, errors: [{pass: 0, exit_code: 3, message: $m}],
        digests_status: (if $dg then "skipped" else "off" end), digests_sha: null, applied: $ap, digests_pass: $dg,
        changed_files: 0, files: [], pass1_files: [], compat_files: [], pass2_files: [], rules: [],
        rule_hits: {official: {}}, compat_status: "skipped", php_floor: null, php_ceiling: null,
        runner: $prov, file_diffs: []}'
  fi
  die "$_det1" 3
fi
PHP_TARGET="$(resolve_php_target)"
# The PHP floor L of the Rector configs and the ceiling U (ADR 0002).
_b="$(rector_php_bounds "$SUBJECT_ABS" "$PHP_TARGET")"
PHP_FLOOR="${_b%% *}"; PHP_CEIL="${_b##* }"
# The upgrade plan (H4, ADR 0019): the subject's frozen plan, else a fresh
# draft; its PHP floor wins. Without a plan (the resolver refuses), the floor
# above and the previous major's sets.
PLAN="$(plan_for_subject "$DRUPAL_ROOT" "$SUBJECT_ABS" || true)"
if [[ -n "$PLAN" ]]; then
  _pf="$(printf '%s' "$PLAN" | jq -r '.php.floor // empty')"
  [[ -z "$_pf" ]] || PHP_FLOOR="$_pf"
else
  log_warn "No upgrade plan resolves for this subject: rector.php uses the previous major's sets and the floor above."
  _tm="$(resolve_target_major)"
  PLAN="$(plan_render_fallback "$_tm")" \
    || die "No rector.php can be rendered for DRUPILOT_TARGET_MAJOR '$_tm' (expected an integer such as 11)." 1
fi
FLOOR_TOKENS=()
for _t in $(rector_floor_tokens "$PHP_FLOOR" || true); do FLOOR_TOKENS+=("$_t"); done
[[ "${#FLOOR_TOKENS[@]}" -eq 5 ]] || die "Could not derive the Rector tokens of the PHP floor '$PHP_FLOOR'." 1
FLOOR_TOKENS+=("RECTOR_SETS=$(rector_sets_block "$PLAN")" "SKIP_RULES=$(rector_skip_block "$PLAN")"
               "BC_BLOCK=$(rector_bc_block "$PLAN")" "POLYFILLS=$(rector_polyfills_block "$PLAN")")
# The compat pass's rules (ADR 0030): the plan's, checked against the rule
# audit of the installed Rector (scripts/analysis/rector-rule-audit.sh, run
# when the lock holds none for it).
RULE_AUDIT="$(rector_audit_ensure "$DRUPAL_ROOT")"
COMPAT_LIST="$(rector_compat_list "$PLAN" "$PHP_FLOOR" "$PHP_CEIL" "$RULE_AUDIT")"
COMPAT_TOKENS=("SKIP_RULES=$(rector_skip_block "$PLAN")" "COMPAT_RULES=$(rector_compat_rules_block "$COMPAT_LIST")"
               "COMPAT_PHP_VERSION=$(rector_compat_php_id "$COMPAT_LIST" "$RULE_AUDIT" || true)")
COMPAT=0
if rector_compat_needed "$COMPAT_LIST"; then COMPAT=1; fi

log_info "Drupal root : $DRUPAL_ROOT"
log_info "Subject     : $SUBJECT_REL"
log_info "PHP target  : $PHP_TARGET"
if [[ -n "$RUNNER" ]]; then
  log_info "Runner      : DDEV ($RUNNER)"
else
  log_info "Runner      : host (vendor/bin)"
fi
log_info "PHP floor   : $PHP_FLOOR (Rector withPhpVersion and level sets) · ceiling: $PHP_CEIL · compat pass: $([[ "$COMPAT" == "1" ]] && echo yes || echo no)"
if php_target_unconfirmed "$PHP_FLOOR"; then
  log_warn "PHP floor $PHP_FLOOR (PHP 8.5 needs Drupal 11.3 or later): no Rector php85 set is assumed, the main pass uses the highest set drupilot supports."
fi

# --- Verify the Rector binary is present ----------------------------------
if [[ ! -x "$DRUPAL_ROOT/vendor/bin/rector" && ! -f "$DRUPAL_ROOT/vendor/bin/rector" ]]; then
  die "vendor/bin/rector is missing. Install the toolchain first: bash \"$(plugin_root)/scripts/env/install-toolchain.sh\" --dir \"$DRUPAL_ROOT\" (or /drupilot-setup)." 2
fi

# --- Ensure a rector.php exists at the Drupal root (idempotent) -----------
RECTOR_PHP="$DRUPAL_ROOT/rector.php"
VENDOR_RECTOR="$DRUPAL_ROOT/vendor/palantirnet/drupal-rector/rector.php"
TEMPLATE_RECTOR="$(plugin_root)/templates/rector.php.tmpl"

# Current drupilot template generation (the marker line in the template header).
RECTOR_TEMPLATE_VERSION="$(grep -oE 'drupilot-template-version: [0-9]+' "$TEMPLATE_RECTOR" 2>/dev/null | sed -n '1p' || true)"

# write_rector_from_template [-] — render the drupilot template into rector.php
# (and keep its sha256 in the lock), or to STDOUT with "-".
write_rector_from_template() {
  local to="${1:-$RECTOR_PHP}"
  render_template "$TEMPLATE_RECTOR" "$to" \
    "SUBJECT_PATH=$SUBJECT_REL" "PHP_TARGET=$PHP_TARGET" "DRUPAL_TARGET=$(resolve_drupal_target)" \
    ${FLOOR_TOKENS[@]+"${FLOOR_TOKENS[@]}"} \
    || die "Could not render $TEMPLATE_RECTOR into $to." 1
  [[ "$to" == "-" ]] || render_sha_record "$DRUPAL_ROOT" rector.php "$RECTOR_PHP" "$TEMPLATE_RECTOR"
  return 0
}

# backup_config [file] — back a config (default rector.php) up with
# config_backup (<root>/.drupilot/backups/, the same place render-templates.sh
# --force uses) and print the path.
backup_config() {
  config_backup "$DRUPAL_ROOT" "${1:-$RECTOR_PHP}" || die "Could not back up ${1:-$RECTOR_PHP}." 1
}

if [[ -f "$RECTOR_PHP" ]]; then
  # Detect legacy API: the old format uses `$rectorConfig->sets([` instead of
  # `RectorConfig::configure()`. If found, regenerate from the drupilot template
  # so the port is not silently run with an incomplete ruleset.
  if ! grep -q "RectorConfig::configure" "$RECTOR_PHP"; then
    log_warn "rector.php uses the legacy API. Regenerating from the drupilot template..."
    if [[ -f "$TEMPLATE_RECTOR" ]]; then
      write_rector_from_template
      log_ok "rector.php regenerated from the drupilot template (subject: $SUBJECT_REL)."
    else
      die "rector.php uses the legacy API and no template is available to regenerate it. Run /drupilot-setup first." 2
    fi
  elif grep -q "drupilot — rector.php" "$RECTOR_PHP" \
       && [[ -n "$RECTOR_TEMPLATE_VERSION" && -f "$TEMPLATE_RECTOR" ]] \
       && ! grep -qF "$RECTOR_TEMPLATE_VERSION" "$RECTOR_PHP"; then
    # A rector.php drupilot generated from an OLDER template: it lacks the
    # risky-rule skips (Form API callbacks -> closures, #[\Override], readonly,
    # (string) casts), so regenerate it. The old copy is backed up first.
    _bk="$(backup_config)"
    write_rector_from_template
    log_warn "rector.php was generated by an older drupilot template; regenerated (${RECTOR_TEMPLATE_VERSION}). Previous copy: ${_bk#"$DRUPAL_ROOT"/}"
  elif grep -q "drupilot — rector.php" "$RECTOR_PHP" \
       && render_sha_matches "$DRUPAL_ROOT" rector.php "$RECTOR_PHP" \
       && [[ "$(write_rector_from_template - 2> /dev/null | sha256_hex)" != "$(sha256_hex < "$RECTOR_PHP")" ]]; then
    # An untouched render (its sha256 is the one kept in the lock) for another
    # plan, PHP floor or subject: regenerate it.
    _bk="$(backup_config)"
    write_rector_from_template
    log_warn "rector.php was an untouched drupilot render for another plan, PHP floor or subject; regenerated. Previous copy: ${_bk#"$DRUPAL_ROOT"/}"
  elif grep -q "drupilot — rector.php" "$RECTOR_PHP" \
       && _old_floor="$(rector_config_floor "$RECTOR_PHP")" && [[ -n "$_old_floor" && "$_old_floor" != "$PHP_FLOOR" ]]; then
    # The floor moved since rector.php was rendered (e.g. the core target
    # chosen at port time is not the one setup assumed).
    if rector_config_pristine "$TEMPLATE_RECTOR" "$RECTOR_PHP"; then
      _bk="$(backup_config)"
      write_rector_from_template
      log_warn "rector.php targeted the PHP floor $_old_floor; the declared core range and require.php now give $PHP_FLOOR. Regenerated (it was an untouched drupilot render). Previous copy: ${_bk#"$DRUPAL_ROOT"/}"
    else
      log_warn "rector.php targets PHP $_old_floor (withPhpVersion), but the PHP floor of the declared core range and require.php is $PHP_FLOOR; it is not a known untouched drupilot render (edited by hand, or its sha256 is not kept in the lock), so it is left untouched."
      if version_ge "$_old_floor" "$PHP_FLOOR"; then
        log_warn "Rules up to PHP $_old_floor may emit code PHP $PHP_FLOOR cannot run. Re-render it (the current copy is backed up):"
      else
        log_warn "Rector will modernize less than the floor allows. Re-render it (the current copy is backed up):"
      fi
      log_plain "   bash \"$(plugin_root)/scripts/env/render-templates.sh\" --subject \"$SUBJECT_ABS\" --only rector --force"
      log_plain "   (it re-renders rector-compat.php too)."
    fi
  else
    log_ok "rector.php already present at the Drupal root (left untouched)."
    # The current render, kept under another sha256 or none (a cleared or
    # moved lock): keep its sha256 again, so the next plan move regenerates it.
    if grep -q "drupilot — rector.php" "$RECTOR_PHP" && [[ -f "$(lock_path "$DRUPAL_ROOT")" ]] \
       && ! render_sha_matches "$DRUPAL_ROOT" rector.php "$RECTOR_PHP" \
       && [[ "$(write_rector_from_template - 2> /dev/null | sha256_hex)" == "$(sha256_hex < "$RECTOR_PHP")" ]]; then
      render_sha_record "$DRUPAL_ROOT" rector.php "$RECTOR_PHP" "$TEMPLATE_RECTOR"
    fi
    if ! grep -q "drupilot — rector.php" "$RECTOR_PHP" \
       && ! grep -q "ArrayToFirstClassCallableRector" "$RECTOR_PHP"; then
      log_warn "Your own rector.php does not skip ArrayToFirstClassCallableRector: with a PHP 8.1+ set it turns"
      log_warn "Form/Render API callbacks ([\$this, 'method']) into unserializable closures. See templates/rector.php.tmpl"
      log_warn "for the recommended skip list; check-port-safety.sh flags any such conversion after the port."
    fi
    if ! grep -q "drupilot — rector.php" "$RECTOR_PHP" && ! grep -q "withPhpVersion" "$RECTOR_PHP"; then
      log_warn "Your own rector.php has no withPhpVersion(): Rector then takes the PHP version from composer.json or the"
      log_warn "running PHP, and may emit code PHP $PHP_FLOOR (the floor of the declared core range) cannot run. Add"
      log_warn "->withPhpVersion(PhpVersion::PHP_${PHP_FLOOR//./}) and stop the level sets there (see templates/rector.php.tmpl)."
    fi
  fi
elif [[ -f "$TEMPLATE_RECTOR" ]]; then
  # The template uses {{PLACEHOLDER}} tokens; substitute the ones we know
  # (literally, via the same renderer as render-templates.sh).
  write_rector_from_template
  log_ok "Wrote rector.php from the drupilot template (subject: $SUBJECT_REL)."
elif [[ -f "$VENDOR_RECTOR" ]]; then
  # Fallback: vendor example file. It uses the legacy API and may be incomplete;
  # prefer the drupilot template whenever available.
  cp "$VENDOR_RECTOR" "$RECTOR_PHP"
  log_warn "rector.php copied from vendor/palantirnet/drupal-rector/rector.php (legacy fallback). Run /drupilot-setup to regenerate it from the drupilot template."
else
  die "No rector.php found and no source to create one (neither $TEMPLATE_RECTOR nor $VENDOR_RECTOR exists)." 2
fi

# --- Ensure rector-compat.php when the compat pass runs (ADR 0002) ---------
RECTOR_COMPAT_PHP="$DRUPAL_ROOT/rector-compat.php"
TEMPLATE_COMPAT="$(plugin_root)/templates/rector-compat.php.tmpl"
if [[ "$COMPAT" == "1" ]]; then
  [[ -f "$TEMPLATE_COMPAT" ]] || die "The compat pass needs $TEMPLATE_COMPAT, which is missing." 2
  COMPAT_TEMPLATE_VERSION="$(grep -oE 'drupilot-template-version: [0-9]+' "$TEMPLATE_COMPAT" 2>/dev/null | sed -n '1p' || true)"
  # write_compat_from_template [-] — render rector-compat.php (and keep its
  # sha256 in the lock), or to STDOUT with "-".
  write_compat_from_template() {
    local to="${1:-$RECTOR_COMPAT_PHP}"
    render_template "$TEMPLATE_COMPAT" "$to" "SUBJECT_PATH=$SUBJECT_REL" "${COMPAT_TOKENS[@]}" \
      || die "Could not render $TEMPLATE_COMPAT into $to." 1
    [[ "$to" == "-" ]] || render_sha_record "$DRUPAL_ROOT" rector-compat.php "$RECTOR_COMPAT_PHP" "$TEMPLATE_COMPAT"
    return 0
  }
  if [[ ! -f "$RECTOR_COMPAT_PHP" ]]; then
    write_compat_from_template
    log_ok "Wrote rector-compat.php from the drupilot template (the compat pass for the PHP floor $PHP_FLOOR)."
  elif grep -q "drupilot — rector-compat.php" "$RECTOR_COMPAT_PHP" \
       && [[ -n "$COMPAT_TEMPLATE_VERSION" ]] && ! grep -qF "$COMPAT_TEMPLATE_VERSION" "$RECTOR_COMPAT_PHP"; then
    _bk="$(backup_config "$RECTOR_COMPAT_PHP")"
    write_compat_from_template
    log_warn "rector-compat.php was generated by an older drupilot template; regenerated (${COMPAT_TEMPLATE_VERSION}). Previous copy: ${_bk#"$DRUPAL_ROOT"/}"
  elif grep -q "drupilot — rector-compat.php" "$RECTOR_COMPAT_PHP" \
       && { render_sha_matches "$DRUPAL_ROOT" rector-compat.php "$RECTOR_COMPAT_PHP" \
            || rector_config_pristine "$TEMPLATE_COMPAT" "$RECTOR_COMPAT_PHP"; } \
       && [[ "$(write_compat_from_template - 2> /dev/null | sha256_hex)" != "$(sha256_hex < "$RECTOR_COMPAT_PHP")" ]]; then
    # An untouched render for another plan or subject (a test-bed shared by
    # several modules): regenerate it.
    _bk="$(backup_config "$RECTOR_COMPAT_PHP")"
    write_compat_from_template
    log_warn "rector-compat.php was an untouched drupilot render for another plan or subject; regenerated. Previous copy: ${_bk#"$DRUPAL_ROOT"/}"
  else
    log_ok "rector-compat.php already present at the Drupal root (left untouched)."
    # Rector processes the subject named on its command line, but stops on a
    # path of withPaths() that does not exist: name them.
    _gone="$(rector_config_missing_paths "$DRUPAL_ROOT" "$RECTOR_COMPAT_PHP" | tr '\n' ' ')"
    if [[ -n "$_gone" ]]; then
      log_warn "rector-compat.php (kept: edited by hand) names a path that does not exist in withPaths(): ${_gone% }. Rector stops the compat pass on it."
      if grep -q "drupilot — rector-compat.php" "$RECTOR_COMPAT_PHP"; then
        log_plain "   Re-render it for this module (the current copy is backed up):"
        log_plain "   bash \"$(plugin_root)/scripts/env/render-templates.sh\" --subject \"$SUBJECT_ABS\" --only rector-compat --force"
      else
        log_plain "   Fix its withPaths()."
      fi
    fi
    # The current render under another sha256 or none: keep its sha256 again.
    if grep -q "drupilot — rector-compat.php" "$RECTOR_COMPAT_PHP" && [[ -f "$(lock_path "$DRUPAL_ROOT")" ]] \
       && ! render_sha_matches "$DRUPAL_ROOT" rector-compat.php "$RECTOR_COMPAT_PHP" \
       && [[ "$(write_compat_from_template - 2> /dev/null | sha256_hex)" == "$(sha256_hex < "$RECTOR_COMPAT_PHP")" ]]; then
      render_sha_record "$DRUPAL_ROOT" rector-compat.php "$RECTOR_COMPAT_PHP" "$TEMPLATE_COMPAT"
    fi
  fi
fi

# --- Helpers --------------------------------------------------------------
# run_rector_pass <pass:1|2|3> <dry_run:0/1> [extra args...] -> runs Rector
# with its JSON report (--output-format=json, no progress bar: the same bytes
# for the same code and config), leaves the report in RECTOR_RAW, prints its
# STDERR and a human-readable rendering of the report (each file's diff and
# applied rules) on STDERR, and returns 1 when the run did not finish normally
# (rector_json_ok), recorded in ERRORS_JSON with the reason
# (rector_json_error).
RECTOR_RAW=""
ERRORS_JSON="[]"
FAILED_PASSES=""
run_rector_pass() {
  local pass="$1" dry="$2"; shift 2
  local -a cmd=()
  [[ -n "$RUNNER" ]] && read -r -a cmd <<<"$RUNNER"
  # --clear-cache: Rector's file cache is shared by every config that runs in
  # the same PHP (this rector.php, the digests all.php, the attributes pass of
  # convert-attributes.sh) and is not keyed on the config's rules, so a file
  # another config cached as "unchanged" would be skipped here: an --apply
  # after another config's run silently changed nothing. A module is small, so
  # every pass starts from an empty cache.
  cmd+=(vendor/bin/rector process "$SUBJECT_REL" --clear-cache --no-progress-bar --output-format=json)
  if [[ "$dry" == "1" ]]; then cmd+=(--dry-run); fi
  cmd+=("$@")
  log_step "Rector: ${cmd[*]}"
  # STDOUT is the JSON report, STDERR the rest; a non-zero rc must not abort the
  # script (a dry-run that finds changes exits 2), so it is classified below.
  local rc=0 errf err=""
  errf="$(mktemp "${TMPDIR:-/tmp}/drupilot-rector.XXXXXX")"
  RECTOR_RAW="$("${cmd[@]}" 2> "$errf")" || rc=$?
  # `ddev exec` reports ANY non-zero exit with a "Failed to execute command
  # ...: exit status N" line on STDERR; the report says what happened.
  err="$(grep -vE 'Failed to execute command .*: exit status [0-9]+' "$errf" || true)"
  rm -f "$errf"
  [[ -z "$err" ]] || printf '%s\n' "$err" >&2
  RECTOR_RAW="$(rector_json_drop_idle "$RECTOR_RAW")"
  rector_report_human "$RECTOR_RAW" >&2
  if ! rector_json_ok "$rc" "$RECTOR_RAW"; then
    local msg; msg="$(rector_json_error "$RECTOR_RAW" "$err")"
    FAILED_PASSES="$FAILED_PASSES $pass"
    if have_cmd jq; then
      ERRORS_JSON="$(printf '%s' "$ERRORS_JSON" | jq -c --argjson p "$pass" --argjson rc "$rc" --arg m "$msg" \
        '. + [{pass:$p, exit_code:$rc, message:$m}]')"
    fi
    log_err "Rector pass $pass FAILED (exit $rc) — this is a crash, not a 'no changes' result:"
    printf '%s\n' "$msg" | sed 's/^/     /' >&2
    return 1
  fi
  return 0
}

# rector_report_human <json> -> Rector's report for a person: each changed
# file, its diff and the rules applied to it, from the JSON report.
rector_report_human() {
  printf '%s' "${1:-}" | jq -r '
    ((.file_diffs // []) | sort_by(.file)) as $d
    | if ($d | length) == 0 then "No file changed by this pass."
      else "\($d | length) file(s) with changes", "",
        ($d | to_entries[] | "\(.key + 1)) \(.value.file)", "", (.value.diff | rtrimstr("\n")), "",
          "Applied rules:", ((.value.applied_rectors // [])[] | " * \(split("\\") | last)"), "")
      end' 2> /dev/null || true
  return 0
}

# --- Dry-run record (an --apply must change what its dry-run announced) -----
# A dry-run records how many files each pass would change, with the subject's
# digest and the rector.php checksum. An --apply on the SAME code and config
# that then changes nothing in a pass whose dry-run announced changes is an
# error (a stale cache or a broken run), never "0 files changed, ok".
DRYRUN_REC="$(project_state_dir "$SUBJECT_ABS")/rector-dryrun.json"
PRE_DIGEST="$(subject_digest "$SUBJECT_ABS")"
RECTOR_SUM="$(cksum < "$RECTOR_PHP" 2>/dev/null | awk '{ print $1 "-" $2 }' || true)"
if [[ "$COMPAT" == "1" ]]; then
  RECTOR_SUM="$RECTOR_SUM+$(cksum < "$RECTOR_COMPAT_PHP" 2>/dev/null | awk '{ print $1 "-" $2 }' || true)"
fi

# --- Pass 1: official palantirnet/drupal-rector ---------------------------
hr
log_step "Pass 1 — palantirnet/drupal-rector (official, stable)"
PASS1_OK=1
if [[ "$APPLY" == "1" ]]; then
  run_rector_pass 1 0 || PASS1_OK=0
else
  log_info "Dry-run (no files modified). Use --apply to write changes."
  run_rector_pass 1 1 || PASS1_OK=0
fi
PASS1_RAW="$RECTOR_RAW"
# Whether pass 1 itself finished normally and, on --apply, did what its dry-run
# announced (cleared below when it did not); a later compat crash clears only
# PASS1_OK, since an --apply has written pass 1's changes by then.
PASS1_RAN_OK="$PASS1_OK"

# --- Compat pass: rector-compat.php (ADR 0002) ---------------------------------
PASS3_RAW=""
COMPAT_STATUS="off"       # off | ok | error | skipped
if [[ "$COMPAT" == "1" && "$PASS1_OK" != "1" ]]; then
  COMPAT_STATUS="skipped"
  hr
  log_warn "Skipping the compat pass: the official pass crashed, so the toolchain is broken (fix it first)."
elif [[ "$COMPAT" == "1" ]]; then
  hr
  log_step "Compat pass — PHP deprecation fixes that still run on PHP $PHP_FLOOR (rector-compat.php)"
  if [[ "$APPLY" == "1" ]]; then
    run_rector_pass 3 0 --config rector-compat.php || true
  else
    run_rector_pass 3 1 --config rector-compat.php || true
  fi
  PASS3_RAW="$RECTOR_RAW"
  case " $FAILED_PASSES " in
    *" 3 "*) COMPAT_STATUS="error"; PASS1_OK=0;;
    *) COMPAT_STATUS="ok";;
  esac
fi

# --- Pass 2: complementary dbuytaert/drupal-digests (optional) ------------
PASS2_RAW=""
DIGESTS_FILTER='null'; DIGESTS_KEPT=""
TMP_DIGESTS_RULES="$(mktemp "${TMPDIR:-/tmp}/drupilot-digests-rules.XXXXXX")"
TMP_DIGESTS_SKIPS="$(mktemp "${TMPDIR:-/tmp}/drupilot-digests-skips.XXXXXX")"
TMP_DIGESTS_OFFICIAL="$(mktemp "${TMPDIR:-/tmp}/drupilot-digests-official.XXXXXX")"
TMP_DIGESTS_BROKEN="$(mktemp "${TMPDIR:-/tmp}/drupilot-digests-broken.XXXXXX")"
trap 'rm -f "$TMP_DIGESTS_RULES" "$TMP_DIGESTS_SKIPS" "$TMP_DIGESTS_OFFICIAL" "$TMP_DIGESTS_BROKEN" 2> /dev/null || true' EXIT
DIGESTS_RULESET='null'
DIGESTS_REFUSED=""
# A verdict an autonomous run recorded (digests-decisions.sh: by "auto") is
# its safe default, not the developer's review: only an autonomous run
# replays it.
DIGESTS_AUTO=false
if [[ "${DIGESTS_AUTO_FLAG:-0}" == "1" ]] || config_bool DRUPILOT_AUTONOMOUS 0; then DIGESTS_AUTO=true; fi
DIGESTS_STATUS="off"      # off | ok | error | skipped
DIGESTS_SHA=""
DIGESTS_FROM_LOCK=0
if [[ "$USE_DIGESTS" == "1" ]]; then DIGESTS_STATUS="skipped"; fi
if [[ "$USE_DIGESTS" == "1" && "$PASS1_OK" != "1" ]]; then
  hr
  log_warn "Skipping the digests pass: the official or the compat pass crashed, so the toolchain is broken (fix it first)."
elif [[ "$USE_DIGESTS" == "1" ]]; then
  hr
  log_step "Pass 2 — dbuytaert/drupal-digests (complementary, AI-generated)"
  log_warn "Digests rules are UNLICENSED, AI-generated and target the development edge."
  log_warn "They may migrate APIs deprecated in 11.2+ and removed in 12.0, which can raise"
  log_warn "the effective core_version_requirement. Workflow: dry-run -> review diff -> apply -> validate."

  # --- Resolve the digests ref/SHA (reproducible by default) --------------
  # Decision: the default ref stays 'main'. In deterministic mode the SHA that
  # 'main' first resolved is frozen in the per-project lockfile and reused, so the
  # same project always runs the same digests rules without maintaining a manual
  # pin. A --digests-ref DIFFERENT from the configured default is an explicit
  # intent: it wins and refreshes the lock. DRUPILOT_DETERMINISTIC=false always
  # re-resolves the live ref. (`--digests-ref main`, the redundant default some
  # callers pass, is treated as "not forced" so the lock still applies.)
  CONFIGURED_REF="$(config_get DRUPILOT_DIGESTS_REF "main")"
  FREEZE_SHA=1
  if [[ -n "$DIGESTS_REF" && "$DIGESTS_REF" != "$CONFIGURED_REF" ]]; then
    REF="$DIGESTS_REF"
  elif deterministic_mode && [[ -n "$(lock_get .digests.sha "")" ]]; then
    REF="$(lock_get .digests.sha "")"
    FREEZE_SHA=0
    DIGESTS_FROM_LOCK=1
    log_info "Deterministic mode: reusing the digests SHA frozen in the lockfile ($REF)."
  else
    REF="$CONFIGURED_REF"
  fi
  REPO_URL="$(config_json .digests.repo_url "https://github.com/dbuytaert/drupal-digests.git")"
  CFG_REL="$(config_json .digests.config_path "rector/all.php")"
  CACHE="$(digests_cache_dir)"

  # Resolve the config to use: explicit --config wins; otherwise the cloned repo.
  if [[ -n "$DIGESTS_CONFIG" ]]; then
    [[ -f "$DIGESTS_CONFIG" ]] || die "Explicit --config not found: $DIGESTS_CONFIG" 1
    CONFIG_PATH="$(cd "$(dirname "$DIGESTS_CONFIG")" && pwd)/$(basename "$DIGESTS_CONFIG")"
    log_info "Using explicit digests config: $CONFIG_PATH"
  else
    # Clone/update the cache, make HEAD exactly $REF, and VERIFY it. A pinned SHA
    # the shallow cache lacks triggers a clean reclone — we never silently reuse a
    # stale cache for a pinned SHA.
    _is_sha=0
    if [[ "$REF" =~ ^[0-9a-f]{7,40}$ ]]; then _is_sha=1; fi
    _digests_checkout_ref() {
      # Detach onto $REF whether it is a branch tip, a tag, or a fetchable SHA.
      git -C "$CACHE" fetch --depth 1 origin "$REF" >/dev/null 2>&1 \
        && git -C "$CACHE" checkout -q --detach FETCH_HEAD >/dev/null 2>&1 && return 0
      git -C "$CACHE" checkout -q "$REF" >/dev/null 2>&1
    }

    if [[ ! -d "$CACHE/.git" ]]; then
      log_info "Cloning $REPO_URL into $CACHE (ref: $REF)"
      rm -rf "$CACHE" 2>/dev/null || true
      git clone --depth 1 --branch "$REF" "$REPO_URL" "$CACHE" >/dev/null 2>&1 \
        || git clone --depth 1 "$REPO_URL" "$CACHE" >/dev/null 2>&1 \
        || die "Failed to clone the digests repo from $REPO_URL. Check your network or skip --digests." 2
    fi
    log_info "Setting digests cache to ref: $REF"
    _digests_checkout_ref || true
    DIGESTS_SHA="$(git -C "$CACHE" rev-parse HEAD 2>/dev/null || true)"

    # A pinned SHA that did not check out -> reclone fresh and try once more.
    if [[ "$_is_sha" == "1" && ( -z "$DIGESTS_SHA" || "$DIGESTS_SHA" != "$REF"* ) ]]; then
      log_warn "Digests cache HEAD ($DIGESTS_SHA) != pinned ref ($REF); recloning."
      rm -rf "$CACHE" 2>/dev/null || true
      git clone --depth 1 "$REPO_URL" "$CACHE" >/dev/null 2>&1 \
        || die "Failed to reclone the digests repo from $REPO_URL." 2
      _digests_checkout_ref || true
      DIGESTS_SHA="$(git -C "$CACHE" rev-parse HEAD 2>/dev/null || true)"
      if [[ -z "$DIGESTS_SHA" || "$DIGESTS_SHA" != "$REF"* ]]; then
        die "Could not check out the pinned digests SHA '$REF'. Retry online, refresh the lock (DRUPILOT_DETERMINISTIC=false), or skip --digests." 2
      fi
    fi

    if [[ -n "$DIGESTS_SHA" ]]; then log_ok "Digests at $DIGESTS_SHA (ref: $REF)."; fi
    # The SHA is frozen in the lockfile only after the pass finished normally
    # (below), so a broken upstream commit is never pinned for the project.

    CONFIG_PATH="$CACHE/$CFG_REL"
    [[ -f "$CONFIG_PATH" ]] || die "Digests config not found after clone/update: $CONFIG_PATH" 2
  fi

  # The DDEV container sees the root as its working directory: a config under
  # the root is passed relative to it. One outside is staged under
  # <root>/.drupilot/digests/<key>/ (self-ignored, never in a patch) so the
  # pass runs in the bed like the others (DET-1: no host fallback): the
  # digests checkout's whole directory (its all.php loads its rules from
  # __DIR__), reused per SHA; an explicit --config, the file alone, staged
  # again on every run (an explicit config that loads files beside it must
  # live under the Drupal root). A staging failure is a digests error
  # (partial, exit 4), never the end of a run whose official pass already ran.
  DIGESTS_RUNNER="$RUNNER"
  # The checkout's all.php is filtered (03-R17, 05-R6): staged under the root
  # on the host too, so the filtered copy sits beside the rules it loads.
  FILTER=0; [[ -n "$CONFIG_PATH" && -z "$DIGESTS_CONFIG" ]] && FILTER=1
  if [[ -n "$RUNNER" && -n "$CONFIG_PATH" && "$CONFIG_PATH" == "$DRUPAL_ROOT"/* ]]; then
    CONFIG_PATH="${CONFIG_PATH#"$DRUPAL_ROOT"/}"
  elif [[ -n "$CONFIG_PATH" && ( -n "$RUNNER" || "$FILTER" == "1" ) ]]; then
    _cdir="$(dirname "$CONFIG_PATH")"; _whole=1
    [[ -n "$DIGESTS_CONFIG" ]] && _whole=0
    if [[ -n "$DIGESTS_CONFIG" || -z "$DIGESTS_SHA" ]]; then
      _key="config-$(printf '%s' "$CONFIG_PATH" | sha256_hex | cut -c1-16)"
    else
      _key="$(printf '%s' "$DIGESTS_SHA" | cut -c1-16)"
    fi
    _sd="$DRUPAL_ROOT/.drupilot/digests/$_key"; _ok=1
    mkdir -p "$DRUPAL_ROOT/.drupilot" 2> /dev/null || _ok=0
    [[ -f "$DRUPAL_ROOT/.drupilot/.gitignore" ]] || printf '*\n' > "$DRUPAL_ROOT/.drupilot/.gitignore" 2> /dev/null || true
    if [[ "$_ok" == "1" && ( -n "$DIGESTS_CONFIG" || ! -f "$_sd/.staged" ) ]]; then
      [[ "$_sd" == "$DRUPAL_ROOT"/.drupilot/digests/* && -d "$_sd" ]] && rm -rf "$_sd"
      if [[ "$_whole" == "1" ]]; then
        { mkdir -p "$_sd" && fast_copy_tree "$_cdir" "$_sd/$(basename "$_cdir")" > /dev/null; } 2> /dev/null || _ok=0
      else
        { mkdir -p "$_sd/$(basename "$_cdir")" && cp "$CONFIG_PATH" "$_sd/$(basename "$_cdir")/"; } 2> /dev/null || _ok=0
      fi
      [[ "$_ok" == "1" ]] && printf '%s\n' "$CONFIG_PATH" > "$_sd/.staged"
    fi
    if [[ "$_ok" == "1" ]]; then
      CONFIG_PATH="${_sd#"$DRUPAL_ROOT"/}/$(basename "$_cdir")/$(basename "$CONFIG_PATH")"
      log_info "Digests config staged under the project root for the bed: $CONFIG_PATH"
    else
      _m="Could not stage the digests config under $DRUPAL_ROOT/.drupilot/digests/ for the bed."
      log_err "$_m"
      FAILED_PASSES="$FAILED_PASSES 2"; DIGESTS_STATUS="error"; CONFIG_PATH=""
      ERRORS_JSON="$(printf '%s' "$ERRORS_JSON" | jq -c --arg m "$_m" '. + [{pass: 2, exit_code: 2, message: $m}]')"
    fi
  fi

  # The filtered all.php: without the rules the official pass already applies
  # (drupal-rector's implemented-digests.yml at the installed version: an
  # entry whose classes are all registered in a set rector.php loads) and
  # without the rules this module's developer rejected (digests-decisions.json,
  # for this digests SHA and these sources). An entry drupal-rector implements
  # only in a set this port does not load (its Drupal 11 sets on a port to 11)
  # and a config-only entry (no class named) are kept. A frozen yml that cannot
  # be read again is a digests error: the pass would apply other rules than
  # the frozen ones; so is an all.php drupilot cannot read whole, and an
  # --apply whose sources changed since the reviewed dry-run.
  if [[ "$FILTER" == "1" && -n "$CONFIG_PATH" ]]; then
    _adir="$DRUPAL_ROOT/$(dirname "$CONFIG_PATH")"
    _yml=""; _ymlok=1
    if ! _yml="$(digests_implemented_yml "$DRUPAL_ROOT")"; then
      _yml=""
      if deterministic_mode && [[ -n "$(lock_get .digests.implemented_yml_sha256 "")" && "$(lock_get .digests.implemented_yml_ref "")" == "$(digests_rector_version "$DRUPAL_ROOT" | sed 's/^v//; s/^dev-//')" ]]; then
        _ymlok=0
      else
        log_warn "drupal-rector's implemented-digests.yml is not available (offline, or no drupal-rector in composer.lock): no digests rule is skipped as already implemented."
      fi
    fi
    if [[ "$_ymlok" == "0" ]]; then
      _m="The implemented-digests.yml frozen in the lock cannot be read again (offline and not cached, or changed upstream): the digests pass would not apply the frozen rules. Retry online, or refresh the lock (DRUPILOT_DETERMINISTIC=false, or lock-sync.sh --refresh)."
      DIGESTS_REFUSED="$_m"
      log_err "$_m"
      FAILED_PASSES="$FAILED_PASSES 2"; DIGESTS_STATUS="error"; CONFIG_PATH=""
      ERRORS_JSON="$(printf '%s' "$ERRORS_JSON" | jq -c --arg m "$_m" '. + [{pass: 2, exit_code: 2, message: $m}]')"
    else
      digests_rules "$_adir" > "$TMP_DIGESTS_RULES"
      : > "$TMP_DIGESTS_BROKEN"
      digests_official_classes "$DRUPAL_ROOT" "$RECTOR_PHP" > "$TMP_DIGESTS_OFFICIAL"
      digests_implemented_skips "$_yml" "$TMP_DIGESTS_OFFICIAL" > "$TMP_DIGESTS_SKIPS"
      _df="$(digests_decisions_readable "$SUBJECT_ABS")"
      # all.php read whole: every require_once file declares a class it
      # registers, every registered class has its file, and no directive but
      # withFileExtensions / withRules (the filtered copy keeps only those).
      _unread="$( { awk -F'\t' '$2 == "" { print $1 }' "$TMP_DIGESTS_RULES"
                    digests_registered "$_adir" | awk -F'\t' 'NR == FNR { if ($2 != "") have[$2] = 1; next } !($1 in have) { print $1 " (no rule file)" }' "$TMP_DIGESTS_RULES" -
                    grep -oE -- '->with[A-Za-z]+' "$_adir/all.php" | grep -vxE -- '->with(FileExtensions|Rules)' || true; } | LC_ALL=C sort -u | tr '\n' ' ' | sed 's/ $//')"
      if [[ -z "$(awk -F'\t' '$2 != ""' "$TMP_DIGESTS_RULES")" ]]; then _unread="${_unread:-no rule} (no readable rule at all)"; fi
      # An --apply on rules nobody reviewed: once the module has digests
      # verdicts, the last dry-run must be of these sources and these digests
      # rules (an upstream move, or a change of the sources, would otherwise
      # run the rules rejected for the old ones), and every rule it changed
      # files with must have a verdict. Without any verdict the 0.9 behaviour
      # stands (the dry-run's review is the flow's).
      _moved=""
      if [[ "$APPLY" == "1" ]]; then
        _rf="$DRYRUN_REC"; jq -e -s 'length == 1 and (.[0] | type == "object")' "$_rf" > /dev/null 2>&1 || _rf=/dev/null
        _moved="$(jq -r -n --slurpfile dd "$_df" --slurpfile rec "$_rf" --arg sha "$DIGESTS_SHA" \
            --arg inp "$PRE_DIGEST" --argjson auto "$DIGESTS_AUTO" '
          ([($dd[0].decisions // [])[] | select((.by // "developer") != "auto" or $auto)]) as $v
          | ($rec[0] // {}) as $r
          | if ($v | length) == 0 then ""
            elif ($r.subject_digest // "") != $inp or ($r.digests // false) != true or ($r.digests_review | type) != "object" then "sources"
            elif ($r.digests_review.digests_sha // "") != $sha then "rules"
            else ([($r.digests_review.rules // [])[] | .rule]
                  - [$v[] | select(.digests_sha == $sha and .input_hash == $inp) | .rule]) as $p
                 | if ($p | length) > 0 then "pending:" + ($p | join(",")) else "" end end' 2> /dev/null || printf 'sources')"
      fi
      if [[ -n "$_unread" ]]; then
        _m="The digests all.php has a layout drupilot cannot filter safely ($_unread): the digests pass did not run. Update drupilot, or turn the digests layer off (DRUPILOT_USE_DIGESTS_RULES=false)."
      elif [[ "$_moved" == "sources" ]]; then
        _m="No digests dry-run of these sources finished (the module changed since, the last dry-run ran without --digests, or its digests pass failed): the verdicts belong to other sources, so the digests pass did not run. Run the dry-run again (run-rector.sh --digests --json), review its pending rules (digests-decisions.sh), then --apply; digests-decisions.sh --clear forgets every verdict."
      elif [[ "$_moved" == "rules" ]]; then
        _m="The digests rules changed since the last dry-run (another digests SHA): the digests pass did not run. Run the dry-run again, review its pending rules, then --apply."
      elif [[ "$_moved" == pending:* ]]; then
        _m="Digests rules the last dry-run changed files with have no verdict (${_moved#pending:}): the digests pass did not run. Record them with digests-decisions.sh --accept/--reject, then --apply."
      else
        _m=""
      fi
      if [[ -n "$_m" ]]; then
        DIGESTS_REFUSED="$_m"
        log_err "$_m"
        FAILED_PASSES="$FAILED_PASSES 2"; DIGESTS_STATUS="error"; CONFIG_PATH=""
        ERRORS_JSON="$(printf '%s' "$ERRORS_JSON" | jq -c --arg m "$_m" '. + [{pass: 2, exit_code: 2, message: $m}]')"
      else
      DIGESTS_FILTER="$(jq -R -s -c --rawfile sk "$TMP_DIGESTS_SKIPS" --slurpfile dd "$_df" --argjson auto "$DIGESTS_AUTO" \
          --arg sha "$DIGESTS_SHA" --arg inp "$PRE_DIGEST" --arg yml "$_yml" \
          --arg yref "$(lock_get .digests.implemented_yml_ref "")" --arg ysha "$(lock_get .digests.implemented_yml_sha256 "")" '
        ($sk | split("\n") | map(select(length > 0) | split("\t") | {key: .[0], value: .[1]}) | from_entries) as $skip
        | ([($dd[0].decisions // [])[] | select(.digests_sha == $sha and .input_hash == $inp and .verdict == "reject"
              and ((.by // "developer") != "auto" or $auto)) | .rule]) as $rej
        | split("\n") | map(select(length > 0) | split("\t") | {file: .[0], rule: .[1], nid: .[2]})
        | {implemented_yml: (if $yml == "" then null else {ref: $yref, sha256: $ysha} end),
           skipped_implemented: [.[] | select($skip[.nid] == "implemented") | .rule] | sort,
           implemented_not_loaded: [.[] | select($skip[.nid] == "implemented-not-loaded") | .rule] | sort,
           config_only: [.[] | select($skip[.nid] == "config-only") | .rule] | sort,
           rejected: [.[] | select($skip[.nid] != "implemented" and (.rule as $r | $rej | index($r))) | .rule] | sort,
           kept: [.[] | select($skip[.nid] != "implemented" and (.rule as $r | $rej | index($r) | not))]}' "$TMP_DIGESTS_RULES")"
      # Each kept rule file must load. One that does not open with <?php (in
      # any case) is read as inline HTML: its class is never declared and the
      # whole pass would stop ("Expected an existing class name"). One that
      # php -l rejects (one run in the bed, the host php without one; none:
      # not checked) would stop it too. Either is left out on its own, the
      # others run. (A file with no registered class never gets here: the
      # layout check above refuses it, ADR 0026.)
      _lint_files=""; _rel="$(dirname "$CONFIG_PATH")"
      for _rfile in $(jq -r '.kept[].file' <<< "$DIGESTS_FILTER"); do
        if ! LC_ALL=C sed -n '1p' "$_adir/$_rfile" 2> /dev/null | tr -d '\r' | grep_q -i -E '^<\?php([[:space:]]|$)'; then
          _c="$(jq -r --arg f "$_rfile" '.kept[] | select(.file == $f) | .rule' <<< "$DIGESTS_FILTER" | sed -n '1p')"
          printf '%s\t%s\t%s\n' "$_rfile" "$_c" "no-open-tag" >> "$TMP_DIGESTS_BROKEN"
          continue
        fi
        [[ "$_rel/$_rfile" =~ ^[A-Za-z0-9._/-]+$ ]] && _lint_files="$_lint_files $_rel/$_rfile"
      done
      if [[ -n "$_lint_files" ]] && { [[ -n "$DIGESTS_RUNNER" ]] || have_cmd php; }; then
        _lint_cmd="for f in$_lint_files; do php -l \"\$f\" > /dev/null 2>&1 || printf '%s\\n' \"\$f\"; done"
        if [[ -n "$DIGESTS_RUNNER" ]]; then
          _bad="$(cd "$DRUPAL_ROOT" && $DIGESTS_RUNNER "$_lint_cmd" < /dev/null 2> /dev/null || true)"
        else
          _bad="$(cd "$DRUPAL_ROOT" && sh -c "$_lint_cmd" < /dev/null 2> /dev/null || true)"
        fi
        for _b in $_bad; do
          _b="${_b#"$_rel"/}"
          _c="$(jq -r --arg f "$_b" '.kept[] | select(.file == $f) | .rule' <<< "$DIGESTS_FILTER" | sed -n '1p')"
          [[ -n "$_c" ]] && printf '%s\t%s\t%s\n' "$_b" "$_c" "php-lint" >> "$TMP_DIGESTS_BROKEN"
        done
      fi
      # A rule whose constructor asks for a class the installed Rector does not
      # ship (UseNodesToAddCollector, gone from Rector 2.9): Rector builds
      # every registered rule first, so it would stop the whole pass too. Asked
      # of that Rector (scripts/php/digests-check.php), in one run; no answer
      # leaves every rule in.
      _rt=""
      if [[ -n "$_lint_files" ]] && { [[ -n "$DIGESTS_RUNNER" ]] || have_cmd php; }; then _rt="$(stage_runtime "$DRUPAL_ROOT" || true)"; fi
      if [[ -n "$_rt" ]]; then
        _list="$_rt/digests-check.$$.tsv"
        jq -r --arg d "$_rel" '.kept[] | "\($d)/\(.file)\t\(.rule)"' <<< "$DIGESTS_FILTER" \
          | awk -F'\t' -v d="$_rel/" 'FILENAME == ARGV[1] { bad[d $1] = 1; next } !($1 in bad)' "$TMP_DIGESTS_BROKEN" - > "$DRUPAL_ROOT/$_list"
        _chk_cmd="php $_rt/digests-check.php < $_list"
        if [[ -n "$DIGESTS_RUNNER" ]]; then
          _bad="$(cd "$DRUPAL_ROOT" && $DIGESTS_RUNNER "$_chk_cmd" < /dev/null 2> /dev/null || true)"
        else
          _bad="$(cd "$DRUPAL_ROOT" && sh -c "$_chk_cmd" < /dev/null 2> /dev/null || true)"
        fi
        rm -f "$DRUPAL_ROOT/$_list"
        while IFS=$'\t' read -r _b _miss; do
          [[ -n "$_b" && -n "$_miss" ]] || continue
          _b="${_b#"$_rel"/}"
          _c="$(jq -r --arg f "$_b" '.kept[] | select(.file == $f) | .rule' <<< "$DIGESTS_FILTER" | sed -n '1p')"
          [[ -n "$_c" ]] && printf '%s\t%s\t%s\n' "$_b" "$_c" "missing-class" >> "$TMP_DIGESTS_BROKEN"
        done <<< "$_bad"
      fi
      DIGESTS_FILTER="$(jq -c -R -s --argjson f "$DIGESTS_FILTER" '
        (split("\n") | map(select(length > 0) | split("\t") | {file: .[0], rule: .[1], reason: .[2]}) | sort_by(.rule)) as $b
        | $f + {broken: [$b[] | {rule, file, reason}]}
        | .kept = [.kept[] | select(.file as $x | ($b | map(.file) | index($x)) | not)]' "$TMP_DIGESTS_BROKEN")"
      if [[ -s "$TMP_DIGESTS_BROKEN" ]]; then
        if [[ "$(jq '.kept | length' <<< "$DIGESTS_FILTER")" == "0" ]]; then
          log_warn "Every digests rule left to run cannot load ($(jq -r '[.broken[] | "\(.file) (\(.reason))"] | join(", ")' <<< "$DIGESTS_FILTER")): the upstream commit is broken. Pin a known-good digests commit (--digests-ref <sha> or DRUPILOT_DIGESTS_REF), or turn the layer off (DRUPILOT_USE_DIGESTS_RULES=false)."
        else
          log_warn "Digests rule file(s) that cannot load, left out (the other rules run): $(jq -r '[.broken[] | "\(.file) (\(.reason))"] | join(", ")' <<< "$DIGESTS_FILTER")."
        fi
      fi
      {
        printf '<?php\n\ndeclare(strict_types=1);\n\n'
        printf '// Generated by drupilot (run-rector.sh): the rules of all.php without those\n'
        printf "// drupal-rector already implements and those rejected for this module.\n\n"
        printf 'use Rector\\Config\\RectorConfig;\n\n'
        jq -r '.kept[] | "require_once __DIR__ . '"'"'/\(.file)'"'"';"' <<< "$DIGESTS_FILTER"
        printf '\nreturn RectorConfig::configure()\n'
        awk '/->withFileExtensions\(/ { on = 1 } on && !done { print } on && /\]\)/ { done = 1 }' "$_adir/all.php" \
          | tr '\n' ' ' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' | awk 'length > 0 { print "    " $0 }'
        printf '    ->withRules([%s]);\n' "$(jq -r '[.kept[] | .rule + "::class"] | join(", ")' <<< "$DIGESTS_FILTER")"
      } > "$_adir/all.drupilot.php.tmp" && mv -f "$_adir/all.drupilot.php.tmp" "$_adir/all.drupilot.php"
      DIGESTS_KEPT="$(jq '.kept | length' <<< "$DIGESTS_FILTER")"
      DIGESTS_RULESET="$(jq -c '[.kept[].rule] | sort' <<< "$DIGESTS_FILTER")"
      DIGESTS_FILTER="$(jq -c '.kept = (.kept | length)' <<< "$DIGESTS_FILTER")"
      log_info "Digests rules: $DIGESTS_KEPT kept ($(jq '.implemented_not_loaded | length' <<< "$DIGESTS_FILTER") implemented by drupal-rector in a set this port does not load, $(jq '.config_only | length' <<< "$DIGESTS_FILTER") config-only); $(jq '.skipped_implemented | length' <<< "$DIGESTS_FILTER") skipped (the official pass applies them), $(jq '.rejected | length' <<< "$DIGESTS_FILTER") rejected for this module, $(jq '.broken | length' <<< "$DIGESTS_FILTER") left out (cannot load)."
      CONFIG_PATH="$(dirname "$CONFIG_PATH")/all.drupilot.php"
      # Once there are verdicts, an --apply runs only rules the reviewed dry-run
      # ran (a set rector.php no longer loads, or verdicts of another mode,
      # would otherwise add rules nobody reviewed).
      if [[ "$APPLY" == "1" ]]; then
        _extra="$(jq -r -n --slurpfile dd "$_df" --slurpfile rec "$_rf" --argjson ks "$DIGESTS_RULESET" --argjson auto "$DIGESTS_AUTO" '
          ([($dd[0].decisions // [])[] | select((.by // "developer") != "auto" or $auto)] | length) as $n
          | if $n == 0 then "" else ($ks - ($rec[0].digests_ruleset // []) | join(",")) end' 2> /dev/null || printf 'unknown')"
        if [[ -n "$_extra" ]]; then
          _m="The --apply would run digests rules the last dry-run did not ($_extra): the digests pass did not run. Run the dry-run again, review its pending rules, then --apply."
          DIGESTS_REFUSED="$_m"; log_err "$_m"
          FAILED_PASSES="$FAILED_PASSES 2"; DIGESTS_STATUS="error"; CONFIG_PATH=""; DIGESTS_KEPT=""
          ERRORS_JSON="$(printf '%s' "$ERRORS_JSON" | jq -c --arg m "$_m" '. + [{pass: 2, exit_code: 2, message: $m}]')"
        fi
      fi
      if [[ "$DIGESTS_KEPT" == "0" ]]; then
        log_info "No digests rule left to run."
        CONFIG_PATH=""; DIGESTS_STATUS="ok"
      fi
      fi
    fi
  fi

  if [[ -n "$CONFIG_PATH" ]]; then
    if [[ "$APPLY" == "1" ]]; then
      log_warn "Applying digests rules. Review the resulting diff carefully and validate with phpstan + tests."
      RUNNER="$DIGESTS_RUNNER" run_rector_pass 2 0 --config "$CONFIG_PATH" || true
    else
      log_info "Dry-run of the digests pass (no files modified). Use --apply only after reviewing the diff."
      RUNNER="$DIGESTS_RUNNER" run_rector_pass 2 1 --config "$CONFIG_PATH" || true
    fi
    PASS2_RAW="$RECTOR_RAW"
    case " $FAILED_PASSES " in
      *" 2 "*) DIGESTS_STATUS="error";;
      *) DIGESTS_STATUS="ok"
         if [[ "${FREEZE_SHA:-0}" == "1" && -n "$DIGESTS_SHA" ]]; then
           lock_set .digests.sha "$DIGESTS_SHA" 2>/dev/null || true
           lock_set .digests.ref "$CONFIGURED_REF" 2>/dev/null || true
           log_info "Froze the digests SHA in the lockfile (reused on later runs while deterministic)."
         fi;;
    esac
  fi
fi

# --- Summary --------------------------------------------------------------
hr
PASS1_FILES="$(rector_json_files "$PASS1_RAW")"
PASS2_FILES=""
[[ -n "$PASS2_RAW" ]] && PASS2_FILES="$(rector_json_files "$PASS2_RAW")"
PASS3_FILES=""
[[ -n "$PASS3_RAW" ]] && PASS3_FILES="$(rector_json_files "$PASS3_RAW")"
CHANGED="$( { printf '%s\n' "$PASS1_FILES"; printf '%s\n' "$PASS3_FILES"; printf '%s\n' "$PASS2_FILES"; } | grep -v '^$' | sort -u || true)"

# The rules each pass applied: the short names of its report's
# applied_rectors (rector_json_rule_hits: {Rule: files}).
H1="$(rector_json_rule_hits "$PASS1_RAW")"; H3="$(rector_json_rule_hits "$PASS3_RAW")"; H2="$(rector_json_rule_hits "$PASS2_RAW")"
# The digests review (05-R6): each rule this run's digests pass changed files
# with, and the developer's verdict on it for this SHA and these sources
# (digests-decisions.sh); the rules rejected earlier were filtered out.
DIGESTS_REVIEW='null'
if [[ "$USE_DIGESTS" == "1" && "$DIGESTS_FILTER" != "null" && "$DIGESTS_STATUS" == "ok" ]]; then
  _df="$(digests_decisions_readable "$SUBJECT_ABS")"
  DIGESTS_REVIEW="$(jq -n -c --argjson h "$H2" --argjson flt "$DIGESTS_FILTER" --slurpfile dd "$_df" --arg sha "$DIGESTS_SHA" --arg inp "$PRE_DIGEST" --argjson auto "$DIGESTS_AUTO" '
    ([($dd[0].decisions // [])[] | select(.digests_sha == $sha and .input_hash == $inp and ((.by // "developer") != "auto" or $auto))]
     | map({key: .rule, value: .verdict}) | from_entries) as $v
    | {digests_sha: $sha, input_hash: $inp,
       rules: [$h | to_entries[] | {rule: .key, files: .value, verdict: ($v[.key] // "pending")}],
       rejected: $flt.rejected}
    | . + {pending: [.rules[] | select(.verdict == "pending") | .rule]}')"
fi

# Dry-run vs apply consistency (see DRYRUN_REC above).
P1N="$(printf '%s\n' "$PASS1_FILES" | grep -c . || true)"
P2N="$(printf '%s\n' "$PASS2_FILES" | grep -c . || true)"
P3N="$(printf '%s\n' "$PASS3_FILES" | grep -c . || true)"
if [[ "$APPLY" != "1" && "$PASS1_OK" == "1" && -n "$PRE_DIGEST" ]] && have_cmd jq; then
  jq -n --arg d "$PRE_DIGEST" --arg r "$RECTOR_SUM" --argjson dg "$([[ "$USE_DIGESTS" == "1" ]] && echo true || echo false)" \
    --arg dc "${DIGESTS_SHA:-$DIGESTS_CONFIG}" --argjson p1 "$P1N" --argjson p2 "$P2N" --arg ds "$DIGESTS_STATUS" \
    --arg f2 "$PASS2_FILES" --arg cs "$COMPAT_STATUS" --argjson p3 "$P3N" --arg f3 "$PASS3_FILES" \
    --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson da "$(subject_digest_algo)" --argjson rv "$DIGESTS_REVIEW" \
    --argjson rs "$DIGESTS_RULESET" \
    '{tool: "run-rector", generated_at: $at, subject_digest: $d, digest_algo: $da, rector_php: $r, digests: $dg,
      digests_config: $dc, digests_status: $ds, pass1_files: $p1, pass2_files: $p2, digests_review: $rv,
      digests_ruleset: $rs,
      pass2_list: ($f2 | split("\n") | map(select(length > 0))),
      compat_status: $cs, compat_files: $p3, compat_list: ($f3 | split("\n") | map(select(length > 0)))}' \
    > "$DRYRUN_REC" 2>/dev/null || true
elif [[ "$APPLY" == "1" && -n "$PRE_DIGEST" && -r "$DRYRUN_REC" ]] && have_cmd jq; then
  _rec="$(jq -c --arg d "$PRE_DIGEST" --arg r "$RECTOR_SUM" 'select(.subject_digest == $d and .rector_php == $r)' "$DRYRUN_REC" 2>/dev/null || true)"
  if [[ -n "$_rec" ]]; then
    _dp1="$(printf '%s' "$_rec" | jq -r '.pass1_files // 0')"
    if [[ "$PASS1_OK" == "1" && "$_dp1" -gt 0 && "$P1N" == "0" ]]; then
      PASS1_OK=0; PASS1_RAN_OK=0; FAILED_PASSES="$FAILED_PASSES 1"
      _m="The dry-run on this same code and rector.php reported $_dp1 file(s) to change, but the apply changed none (a stale Rector cache or a run that skipped the files). Nothing was ported: re-run the dry-run, then --apply."
      ERRORS_JSON="$(printf '%s' "$ERRORS_JSON" | jq -c --arg m "$_m" '. + [{pass: 1, exit_code: 0, message: $m}]')"
      log_err "Pass 1: $_m"
    fi
    # The compat pass runs on pass 1's output, so only the files pass 1 left
    # alone must still change.
    _dp3="$(printf '%s' "$_rec" | jq -r --arg f1 "$PASS1_FILES" '
      ($f1 | split("\n") | map(select(length > 0))) as $p1
      | if .compat_status == "ok"
        then [(.compat_list // [])[] | select(. as $f | any($p1[]; . == $f) | not)] | length else 0 end')"
    if [[ "$COMPAT_STATUS" == "ok" && "$_dp3" -gt 0 && "$P3N" == "0" ]]; then
      PASS1_OK=0; COMPAT_STATUS="error"; FAILED_PASSES="$FAILED_PASSES 3"
      _m="The compat dry-run on this same code and rector-compat.php reported $_dp3 file(s) to change, but the apply changed none."
      ERRORS_JSON="$(printf '%s' "$ERRORS_JSON" | jq -c --arg m "$_m" '. + [{pass: 3, exit_code: 0, message: $m}]')"
      log_err "Compat pass: $_m"
    fi
    # Pass 2 runs on the output of pass 1 and the compat pass, so only the
    # files they left alone must still change (a digests rule may duplicate an
    # official one).
    # Only when the dry-run ran the same digests rules (a verdict recorded
    # after it filters some out).
    _dp2="$(printf '%s' "$_rec" | jq -r --arg dc "${DIGESTS_SHA:-$DIGESTS_CONFIG}" --arg f1 "$PASS1_FILES"$'\n'"$PASS3_FILES" --argjson rs "$DIGESTS_RULESET" '
      ($f1 | split("\n") | map(select(length > 0))) as $p1
      | if .digests and .digests_status == "ok" and .digests_config == $dc and (.digests_ruleset // null) == $rs
        then [(.pass2_list // [])[] | select(. as $f | any($p1[]; . == $f) | not)] | length else 0 end')"
    if [[ "$DIGESTS_STATUS" == "ok" && "$_dp2" -gt 0 && "$P2N" == "0" ]]; then
      DIGESTS_STATUS="error"; FAILED_PASSES="$FAILED_PASSES 2"
      _m="The digests dry-run on this same code and ruleset reported $_dp2 file(s) to change, but the apply changed none."
      ERRORS_JSON="$(printf '%s' "$ERRORS_JSON" | jq -c --arg m "$_m" '. + [{pass: 2, exit_code: 0, message: $m}]')"
      log_err "Pass 2: $_m"
    fi
  fi
fi

APPLIED_RULES="$(jq -rn --argjson a "$H1" --argjson b "$H3" --argjson c "$H2" '[$a, $b, $c | keys[]] | unique | .[]' 2>/dev/null || true)"
RULE_HITS="$(jq -nc --argjson o "$H1" --argjson c "$H3" \
  --argjson d "$H2" \
  '{official: $o} + (if ($c | length) > 0 then {compat: $c} else {} end)
   + (if ($d | length) > 0 then {digests: $d} else {} end)' 2>/dev/null || printf '{}')"

COUNT=0
[[ -n "$CHANGED" ]] && COUNT="$(printf '%s\n' "$CHANGED" | grep -c . || true)"

# FAILED=1: the official pass crashed (no verdict). PARTIAL=1: only the digests
# pass crashed — a problem of that third-party ruleset, not of the toolchain.
FAILED=0; PARTIAL=0
if [[ "$PASS1_OK" != "1" ]]; then FAILED=1
elif [[ "$DIGESTS_STATUS" == "error" ]]; then PARTIAL=1; fi
if [[ "$FAILED" == "1" ]]; then
  log_err "Rector FAILED (pass:${FAILED_PASSES}). Its result is NOT a verdict (no '0 files would change' after a crash)."
  [[ "$COUNT" != "0" ]] && log_warn "$COUNT file(s) were reported before the failure (partial result)."
  toolchain_diagnostics "$DRUPAL_ROOT"
  log_plain "   Check the installed toolchain:  bash \"$(plugin_root)/scripts/env/install-toolchain.sh\" --dir \"$DRUPAL_ROOT\" --smoke-only"
elif [[ "$PARTIAL" == "1" && -n "$DIGESTS_REFUSED" ]]; then
  log_ok "Official pass complete: $(printf '%s\n' "$PASS1_FILES" | grep -c . || true) file(s) $([[ "$APPLY" == "1" ]] && echo changed || echo 'would change') (this verdict stands)."
  log_err "The digests pass did not run: $DIGESTS_REFUSED"
  log_plain "   Nothing is broken: follow that remedy, then run the digests pass again."
elif [[ "$PARTIAL" == "1" ]]; then
  log_ok "Official pass complete: $(printf '%s\n' "$PASS1_FILES" | grep -c . || true) file(s) $([[ "$APPLY" == "1" ]] && echo changed || echo 'would change') (this verdict stands)."
  if [[ -n "$DIGESTS_CONFIG" ]]; then
    log_err "The digests pass CRASHED with the explicit config $DIGESTS_CONFIG."
  else
    log_err "The digests pass CRASHED on digests ${DIGESTS_SHA:-$REF}: that upstream ruleset is broken for this toolchain."
  fi
  log_plain "   This is not a toolchain problem (the official pass ran fine) — do not reinstall the toolchain."
  log_plain "   Fix: pin a known-good digests commit  (--digests-ref <sha>, or DRUPILOT_DIGESTS_REF=<sha>)"
  log_plain "        or skip the layer                (DRUPILOT_USE_DIGESTS_RULES=false)."
  if [[ "$DIGESTS_FROM_LOCK" == "1" ]]; then
    log_plain "   That SHA comes from the lockfile; a forced --digests-ref <sha> refreshes it on its next successful run."
  else
    log_plain "   The SHA was NOT frozen in the lockfile (only a digests pass that finishes normally is pinned)."
  fi
elif [[ "$APPLY" == "1" ]]; then
  log_ok "Rector apply complete. $COUNT file(s) reported as changed."
  log_warn "Next: review the diff, then run phpstan and the test suite to validate."
else
  log_ok "Rector dry-run complete. $COUNT file(s) would change."
  log_info "Re-run with --apply once you have reviewed the proposed diff."
fi

# An --apply that changed files records its rule counts and files in the
# subject's hidden state dir (rector-rules.json): scripts/ai/manifest.sh reads
# them (rector_rules, and the files no manual edit counts), and port-report.sh
# / layer-report.sh fall back to them — also when the compat pass
# crashed after the official pass had written its changes. A later apply that
# changes nothing (a re-run on ported code) keeps the record of the real port.
# Its time and the host path of the subject are under meta (AR-13).
# The applying runs of one port (the same git base: the official pass, then
# the digests pass, ...) accumulate: their files and their rule counts per
# pass add up; a run on another base starts a new record.
# A run with nothing to add only records that it ran: an apply starts the
# record of a port that has none ("0 files rewritten", not "n/a"), and a
# digests pass that finished, a dry run too, sets digests_ran on the port's
# record (the 1.1 site test: "Skipped" for a pass that had found nothing). A
# digests dry run before the port has a record starts one that holds only
# that, its files and rules unknown (the site test "El Fogon": the same
# "Skipped" on a module Rector had nothing to change in).
_rec=0; _dran=false; _rrf="$(rector_rules_file "$SUBJECT_ABS")"
_has=0; [[ -f "$_rrf" ]] && jq -e '(.files | type) == "array"' "$_rrf" > /dev/null 2>&1 && _has=1
[[ "$DIGESTS_STATUS" == "ok" ]] && _dran=true
if have_cmd jq && [[ "$PASS1_RAN_OK" == "1" ]]; then
  if [[ "$APPLY" == "1" && "$COUNT" != "0" ]]; then _rec=1
  elif [[ "$APPLY" == "1" && "$_has" == "0" ]]; then _rec=1
  elif [[ "$_dran" == "true" ]]; then _rec=2; [[ -f "$_rrf" ]] || _rec=3; fi
fi
if [[ "$_rec" != "0" ]]; then
  _pb=""
  if git -C "$SUBJECT_ABS" rev-parse --git-dir > /dev/null 2>&1; then
    _pb="$(git -C "$SUBJECT_ABS" rev-parse --verify --quiet "$(git_port_base_ref "$SUBJECT_ABS" 2> /dev/null || printf HEAD)^{commit}" 2> /dev/null || true)"
  fi
  _prev='{}'
  if [[ -n "$_pb" && -f "$_rrf" ]] && jq -e --arg b "$_pb" 'type == "object" and .port_base == $b and ((.files | type) == "array" or .digests_ran == true)' "$_rrf" > /dev/null 2>&1; then
    _prev="$(jq -c . "$_rrf")"
  fi
  # A dry run's files and rules were only proposed.
  _rh="$RULE_HITS"; _rc="$CHANGED"; _ro="$(printf '%s\n%s' "$PASS1_FILES" "$PASS3_FILES")"; _rd="$PASS2_FILES"
  if [[ "$APPLY" != "1" ]]; then _rh='{}'; _rc=""; _ro=""; _rd=""; fi
  # Nothing to add to another port's record: it stays as it is.
  if [[ "$_rec" == "3" || ( "$_rec" == "2" && "$_has" == "0" && "$_prev" != "{}" ) ]]; then
    jq -n --arg s "$SUBJECT_ABS" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg dsha "$DIGESTS_SHA" --arg pb "$_pb" \
      '{tool: "run-rector", changed_files: null, files: null, official_files: null, digests_files: null,
        port_base: (if $pb == "" then null else $pb end), digests_ran: true,
        digests_sha: (if $dsha == "" then null else $dsha end), rule_hits: null,
        meta: {generated_at: $at, subject: $s}}' > "$(project_state_dir "$SUBJECT_ABS")/rector-rules.json" 2>/dev/null \
      || log_warn "Could not record the digests pass in $_rrf."
  elif [[ "$_rec" == "1" || "$_prev" != "{}" ]]; then jq -n --arg s "$SUBJECT_ABS" --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --argjson h "$_rh" --argjson dran "$_dran" \
    --arg dsha "$DIGESTS_SHA" --arg fl "$_rc" --arg pb "$_pb" --argjson p "$_prev" \
    --arg ofl "$_ro" --arg dfl "$_rd" \
    'def lines: split("\n") | map(select(length > 0));
     (($fl | lines) + ($p.files // []) | unique) as $files
     # The official and compat passes apart from the digests pass, so the
     # report counts the official pass alone (training run 03: a digests
     # change was reported as the official pass changing a file).
     | (($ofl | lines) + ($p.official_files // []) | unique) as $ofiles
     | (($dfl | lines) + ($p.digests_files // []) | unique) as $dfiles
     | (reduce (($p.rule_hits // {}), $h) as $r ({}; reduce ($r | to_entries[]) as $pass (.;
          reduce ($pass.value | to_entries[]) as $rule (.; .[$pass.key][$rule.key] += $rule.value)))) as $hits
     | {tool: "run-rector", changed_files: ($files | length), files: $files,
        official_files: $ofiles, digests_files: $dfiles,
        port_base: (if $pb == "" then null else $pb end),
        digests_ran: ($dran or (($p.digests_ran // false) == true)),
        digests_sha: (if $dsha == "" then ($p.digests_sha // null) else $dsha end), rule_hits: $hits,
        meta: {generated_at: $at, subject: $s}}' \
    > "$(project_state_dir "$SUBJECT_ABS")/rector-rules.json" 2>/dev/null \
    || log_warn "Could not record the applied Rector rules in $(rector_rules_file "$SUBJECT_ABS")."
  fi
fi

# STDOUT: a JSON summary (--json) or the parseable changed-files list.
# Build the JSON arrays by splitting on NEWLINES only (jq -R reads whole lines),
# so a file path containing a space is never split into two bogus entries.
lines_to_json() { printf '%s\n' "${1:-}" | jq -R . | jq -s -c 'map(select(length>0))'; }
# file_diffs_json -> every pass's file_diffs, [{pass: official|compat|digests,
# file, applied_rectors, diff}], in pass order, then sorted by file, each
# entry's applied_rectors sorted (DET-2: Rector lists them in the order its
# parallel jobs end, and its ksort leaves that list as it is). Through pipes
# only: a diff may be larger than a command line.
file_diffs_json() {
  { _fd_pass official "$PASS1_RAW"; _fd_pass compat "$PASS3_RAW"; _fd_pass digests "$PASS2_RAW"; } \
    | jq -s -c 'add // []' 2> /dev/null || printf '[]'
  return 0
}
# _fd_pass <pass> <report> -> that report's file_diffs tagged with the pass, or
# nothing when the report is empty or not JSON.
_fd_pass() {
  [[ -n "${2:-}" ]] || return 0
  printf '%s' "$2" | jq -c --arg p "$1" '[(.file_diffs // [])[] | {pass: $p, file, applied_rectors: ((.applied_rectors // []) | sort), diff}] | sort_by(.file)' 2> /dev/null || true
  return 0
}
if [[ "$AS_JSON" == "1" ]]; then
  if have_cmd jq; then
    file_diffs_json | jq \
      --argjson files "$(lines_to_json "$CHANGED")" \
      --argjson pass1 "$(lines_to_json "$PASS1_FILES")" \
      --argjson pass2 "$(lines_to_json "$PASS2_FILES")" \
      --argjson pass3 "$(lines_to_json "$PASS3_FILES")" --arg cstatus "$COMPAT_STATUS" \
      --arg floor "$PHP_FLOOR" --arg ceil "$PHP_CEIL" \
      --argjson count "$COUNT" --argjson digests "$([[ "$USE_DIGESTS" == "1" ]] && echo true || echo false)" \
      --argjson applied "$([[ "$APPLY" == "1" ]] && echo true || echo false)" \
      --argjson errors "$ERRORS_JSON" \
      --argjson rules "$(lines_to_json "$APPLIED_RULES")" --argjson hits "$RULE_HITS" \
      --arg dstatus "$DIGESTS_STATUS" --arg dsha "$DIGESTS_SHA" \
      --argjson p1ok "$([[ "$PASS1_OK" == "1" ]] && echo true || echo false)" \
      --argjson prov "$(tool_provenance "$DRUPAL_ROOT" "$RUNNER" rector/rector)" \
      --argjson dflt "$DIGESTS_FILTER" --argjson drev "$DIGESTS_REVIEW" \
      '. as $fd | {tool:"rector",
        status:(if ($p1ok | not) then "error" elif ($errors|length) > 0 then "partial" else "ok" end),
        ok:$p1ok, errors:$errors,
        digests_status:$dstatus, digests_sha:(if $dsha == "" then null else $dsha end),
        applied:$applied, digests_pass:$digests, changed_files:$count,
        files:$files, pass1_files:$pass1, compat_files:$pass3, pass2_files:$pass2, rules:$rules,
        rule_hits:$hits, compat_status:$cstatus, php_floor:$floor, php_ceiling:$ceil,
        runner:$prov, file_diffs:$fd, digests_filter:$dflt, digests_review:$drev}'
  fi
elif [[ -n "$CHANGED" ]]; then
  printf '%s\n' "$CHANGED"
fi
[[ "$FAILED" == "1" ]] && exit 3
[[ "$PARTIAL" == "1" ]] && exit 4
exit 0
