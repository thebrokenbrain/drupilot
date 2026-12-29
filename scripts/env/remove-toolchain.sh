#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/env/remove-toolchain.sh
# Take drupilot's Composer dev toolchain back out of your own site once its
# port is done. install-toolchain.sh adds it to the root's composer.json
# (require-dev: drupal-rector, Rector, PHPStan and its extensions, coder,
# drupal/core-dev, ...) and allows its Composer plugins; on a root drupilot did
# not build (testbed_kind none) it first keeps the site's require-dev and
# allow-plugins in the root's state dir (toolchain-origin.json). This script
# removes exactly what was added since:
#   - every toolchain package (config/defaults.json .packages, drush aside) in
#     require-dev that the snapshot did not have: `composer remove --dev
#     --minimal-changes` (no other package of the site moves; without
#     --minimal-changes, Composer before 2.7). A package that stays installed
#     because a package the site requires needs it (drupal/core-dev needs coder
#     and PHPStan) leaves require-dev all the same: Composer reports that as a
#     failure, this script as still_installed;
#   - every Composer plugin drupilot allowed that the snapshot did not allow:
#     `composer config --unset allow-plugins.<plugin>` (nothing when the site
#     allowed every plugin, "allow-plugins": true), and never for a plugin that
#     stays installed: Composer stops on an installed plugin nobody answered for.
# `composer remove` also drops the allow-plugins entry of every package it is
# given, even of one that stays installed: the entries the snapshot had are put
# back (restored_plugins).
# A package the site already required stays, and is listed as kept. When
# drupilot pinned it to the exact version installed and the site's own
# constraint admits that version (~12.0.1 and 12.0.1), the site's constraint
# is put back (restored_constraints); any other one stays as it is now (e.g. a
# drupal/core-dev the core update moved).
#
# A test-bed drupilot built is refused: there the toolchain is the point, and
# /drupilot-clean removes the whole bed. Without a snapshot (the toolchain was
# installed before drupilot 1.3.1) nothing is removed: the toolchain packages
# in require-dev are listed, for you to remove the ones your site did not have.
#
# Changes composer.json and composer.lock, so it is default-safe: it prints the
# plan and acts only after an interactive "yes" or --yes (DRUPILOT_ASSUME_YES
# and DRUPILOT_AUTONOMOUS never imply it); without a terminal and without --yes
# it only prints the plan. The snapshot is deleted after a removal, so a later
# install-toolchain.sh keeps a fresh one.
#
# Usage:
#   remove-toolchain.sh [--dir ROOT | --subject DIR] [--configs] [--dry-run]
#                       [--yes] [--json] [-h|--help]
#     --dir ROOT       the Drupal root (default: the root of the current dir)
#     --subject DIR    a module/theme: its Drupal root
#     --configs        also delete the root configs drupilot rendered
#                      (rector.php, rector-compat.php, phpstan.neon,
#                      phpcs.xml.dist, .ddev/config.testing.yaml) while each
#                      is byte for byte the render
#                      the lock recorded and git does not track it, and
#                      PHPStan's .phpstan-cache/; an edited or committed one
#                      is kept and listed. The block of .gitignore stays: it
#                      hides .drupilot/, which holds the reports
#     --dry-run        print the plan, change nothing
#     --yes            act without asking
#     --json           {ok, status, root, remove: [package], kept: [{name,
#                      origin, now}], unset_plugins: [plugin],
#                      restored_plugins: [plugin],
#                      restored_constraints: [{name, constraint}], unknown: [package],
#                      still_installed: [package], configs: [file],
#                      configs_kept: [{file, reason}]} on STDOUT;
#                      status: removed | nothing |
#                      plan | dry-run | no-snapshot | composer-failed
#     -h, --help       Show this help.
#
# Gate: a running DDEV project for the removal (not for --dry-run or a plan).
# Exit codes: 0 done, nothing to do, or the plan printed · 1 usage error or a
# Composer failure · 2 gate (no Drupal root or composer.json, a test-bed
# drupilot built, DDEV not running).
# =============================================================================
set -euo pipefail

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

ROOT=""
SUBJECT=""
DRY=0
YES=0
CONFIGS=0
AS_JSON=0

usage() { print_usage "$0"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir|--root) ROOT="${2:-}"; shift 2 || die "--dir needs a value" 1;;
    --dir=*|--root=*) ROOT="${1#*=}"; shift;;
    --subject) SUBJECT="${2:-}"; shift 2 || die "--subject needs a value" 1;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --configs) CONFIGS=1; shift;;
    --dry-run) DRY=1; shift;;
    --yes) YES=1; shift;;
    --json) AS_JSON=1; shift;;
    -h|--help) usage; exit 0;;
    *) log_err "Unknown argument: $1"; usage >&2; exit 1;;
  esac
done

have_cmd jq || die "jq is required (run /drupilot-doctor)." 2
if [[ -z "$ROOT" && -n "$SUBJECT" ]]; then
  ROOT="$(subject_project_root "$SUBJECT")"
elif [[ -z "$ROOT" ]]; then
  ROOT="$(drupal_run_root "$PWD" 2> /dev/null || true)"
fi
[[ -n "$ROOT" && -d "$ROOT" ]] || die "Could not locate the Drupal root (pass --dir ROOT)." 2
ROOT="$(cd "$ROOT" && pwd)"
[[ -f "$ROOT/composer.json" ]] || die "No composer.json at $ROOT." 2

STATUS=""; REMOVE="[]"; KEPT="[]"; UNSET="[]"; RESTORED="[]"; RCON="[]"; UNKNOWN="[]"; STILL="[]"; CFG="[]"; CFG_KEPT="[]"
emit() {
  [[ "$AS_JSON" == "1" ]] || return 0
  jq -n --arg st "$STATUS" --arg root "$ROOT" --argjson rm "$REMOVE" --argjson kept "$KEPT" \
    --argjson un "$UNSET" --argjson rs "$RESTORED" --argjson rc "$RCON" --argjson unk "$UNKNOWN" --argjson still "$STILL" --argjson cfg "$CFG" --argjson ck "$CFG_KEPT" \
    '{ok: ($st != "composer-failed"), status: $st, root: $root, remove: $rm, kept: $kept,
      unset_plugins: $un, restored_plugins: $rs, restored_constraints: $rc, unknown: $unk, still_installed: $still, configs: $cfg, configs_kept: $ck}'
  return 0
}

KIND="$(testbed_kind "$ROOT")"
[[ "$KIND" == "none" ]] || die "$ROOT is a test-bed drupilot built ($KIND): its toolchain is what the port runs on. /drupilot-clean removes the whole bed." 2

# site_constraint_admits CONSTRAINT VERSION -> 0 when a plain ^, ~ or >=
# constraint of the site admits VERSION. Any other form is never guessed.
site_constraint_admits() {
  local c="$1" v="$2" op base up
  [[ "$v" =~ ^[0-9]+(\.[0-9]+){1,3}$ ]] || return 1
  # (Last: BASH_REMATCH is the last match's.)
  [[ "$c" =~ ^(\^|~|\>=)([0-9]+(\.[0-9]+){0,2})$ ]] || return 1
  op="${BASH_REMATCH[1]}"; base="${BASH_REMATCH[2]}"
  version_ge "$v" "$base" || return 1
  case "$op" in
    ">=") return 0;;
    "^") [[ "${base%%.*}" != "0" && "${v%%.*}" == "${base%%.*}" ]];;
    # ~1.2 admits 1.x; ~1.2.3 admits 1.2.x.
    *) [[ "$base" == *.* ]] || return 1; up="${base%.*}"; [[ "$v" == "$up."* ]];;
  esac
}

NAMES="$(toolchain_package_names | jq -R . | jq -s -c .)"
ORIGIN="$(toolchain_origin_file "$ROOT")"
CUR="$(jq -c '{require_dev: (."require-dev" // {}), allow_plugins: (.config["allow-plugins"] // null)}' "$ROOT/composer.json")"

# --- The Composer plan ----------------------------------------------------------
SNAP=1
if [[ ! -f "$ORIGIN" ]] || ! jq -e 'type == "object" and (.require_dev | type) == "object"' "$ORIGIN" > /dev/null 2>&1; then
  SNAP=0
  UNKNOWN="$(jq -c --argjson n "$NAMES" '[.require_dev | keys[] | select(. as $k | $n | index($k))]' <<< "$CUR")"
  if [[ "$(jq 'length' <<< "$UNKNOWN")" -gt 0 ]]; then
    log_warn "drupilot kept no snapshot of $ROOT/composer.json (its toolchain was installed before drupilot 1.3.1), so it removes no package."
    log_info "Toolchain packages in require-dev: $(jq -r 'join(", ")' <<< "$UNKNOWN")."
    log_info "Remove the ones your site did not have with: ddev composer remove --dev --minimal-changes <package>..."
  fi
else
  O="$(cat "$ORIGIN")"
  REMOVE="$(jq -c -n --argjson c "$CUR" --argjson o "$O" --argjson n "$NAMES" \
    '[$c.require_dev | keys[] | select(. as $k | ($n | index($k)) and (($o.require_dev | has($k)) | not))]')"
  KEPT="$(jq -c -n --argjson c "$CUR" --argjson o "$O" --argjson n "$NAMES" \
    '[$c.require_dev | to_entries[] | select(.key as $k | ($n | index($k)) and ($o.require_dev | has($k)))
      | {name: .key, origin: ($o.require_dev[.key]), now: .value}]')"
  UNSET="$(jq -c -n --argjson c "$CUR" --argjson o "$O" \
    '["phpstan/extension-installer", "dealerdirect/phpcodesniffer-composer-installer", "mglaman/composer-drupal-lenient"] as $mine
     | if ($c.allow_plugins | type) != "object" then []
       else [$c.allow_plugins | keys[] | select(. as $k | ($mine | index($k))
              and ((($o.allow_plugins | type) == "object" and ($o.allow_plugins | has($k))) | not))]
       end')"
fi

# --- The configs plan (--configs) -------------------------------------------------
# A root config drupilot rendered goes only while it is byte for byte that
# render (the lock's .templates) and git does not track it: an edited or a
# committed file is the site's.
if [[ "$CONFIGS" == "1" ]]; then
  for _f in rector.php rector-compat.php phpstan.neon phpcs.xml.dist .ddev/config.testing.yaml; do
    [[ -f "$ROOT/$_f" ]] || continue
    if git -C "$ROOT" ls-files --error-unmatch "$_f" > /dev/null 2>&1; then
      CFG_KEPT="$(jq -c --arg f "$_f" '. + [{file: $f, reason: "tracked by git"}]' <<< "$CFG_KEPT")"
    elif render_sha_matches "$ROOT" "$_f" "$ROOT/$_f"; then
      CFG="$(jq -c --arg f "$_f" '. + [$f]' <<< "$CFG")"
    else
      CFG_KEPT="$(jq -c --arg f "$_f" '. + [{file: $f, reason: "not the render drupilot recorded (edited, or rendered before the lock kept its hash)"}]' <<< "$CFG_KEPT")"
    fi
  done
  if [[ -d "$ROOT/.phpstan-cache" ]] && ! git -C "$ROOT" ls-files --error-unmatch .phpstan-cache > /dev/null 2>&1; then
    CFG="$(jq -c '. + [".phpstan-cache/"]' <<< "$CFG")"
  fi
fi

if [[ "$SNAP" == "1" ]]; then
  while IFS=$'\t' read -r _p _o _n; do
    [[ -n "$_p" && "$_o" != "$_n" ]] || continue
    site_constraint_admits "$_o" "$_n" || continue
    RCON="$(jq -c --arg p "$_p" --arg c "$_o" '. + [{name: $p, constraint: $c}]' <<< "$RCON")"
  done <<< "$(jq -r '.[] | [.name, .origin, .now] | @tsv' <<< "$KEPT")"
fi
n_rc="$(jq 'length' <<< "$RCON")"

n_rm="$(jq 'length' <<< "$REMOVE")"; n_un="$(jq 'length' <<< "$UNSET")"; n_cfg="$(jq 'length' <<< "$CFG")"
if [[ "$n_rm" -eq 0 && "$n_un" -eq 0 && "$n_cfg" -eq 0 && "$n_rc" -eq 0 ]]; then
  if [[ "$SNAP" == "0" && "$(jq 'length' <<< "$UNKNOWN")" -gt 0 ]]; then STATUS="no-snapshot"
  else log_ok "Nothing to remove: $ROOT has no toolchain package, plugin or config drupilot added."; STATUS="nothing"; fi
  [[ "$(jq 'length' <<< "$CFG_KEPT")" -eq 0 ]] || log_info "Configs kept: $(jq -r 'map("\(.file) (\(.reason))") | join(", ")' <<< "$CFG_KEPT")."
  emit; exit 0
fi

log_info "Toolchain packages drupilot added to require-dev: $(jq -r 'if length == 0 then "none" else join(", ") end' <<< "$REMOVE")"
log_info "Composer plugins drupilot allowed: $(jq -r 'if length == 0 then "none" else join(", ") end' <<< "$UNSET")"
if [[ "$(jq 'length' <<< "$KEPT")" -gt 0 ]]; then
  log_info "Kept (your site required them before): $(jq -r 'map(if .origin == .now then .name else "\(.name) (\(.origin) -> \(.now))" end) | join(", ")' <<< "$KEPT")"
fi
[[ "$n_rc" -eq 0 ]] || log_info "Constraints of your site to put back: $(jq -r 'map("\(.name) \(.constraint)") | join(", ")' <<< "$RCON")"
[[ "$CONFIGS" != "1" ]] || log_info "Root configs drupilot rendered, untouched: $(jq -r 'if length == 0 then "none" else join(", ") end' <<< "$CFG")"
[[ "$(jq 'length' <<< "$CFG_KEPT")" -eq 0 ]] || log_info "Configs kept: $(jq -r 'map("\(.file) (\(.reason))") | join(", ")' <<< "$CFG_KEPT")."

if [[ "$DRY" == "1" ]]; then
  [[ "$n_rm" -eq 0 ]] || log_info "[dry-run] would run: ddev composer remove --dev --minimal-changes --no-interaction $(jq -r 'join(" ")' <<< "$REMOVE")"
  STATUS="dry-run"; emit; exit 0
fi
if [[ "$YES" != "1" ]]; then
  if ! tty_readable || ! DRUPILOT_ASSUME_YES='' confirm "Remove them from $ROOT?"; then
    log_info "Nothing changed. Run again with --yes to remove them."
    STATUS="plan"; emit; exit 0
  fi
fi

if [[ "$n_rm" -gt 0 || "$n_un" -gt 0 || "$n_rc" -gt 0 ]]; then
  have_cmd ddev && [[ -f "$ROOT/.ddev/config.yaml" ]] || die "remove-toolchain.sh runs Composer in the site's DDEV project, and $ROOT has none." 2
  ddev_ensure_running "$ROOT" || die "The DDEV project of $ROOT is not running (ddev start)." 2
fi
cd "$ROOT"
if [[ "$n_rm" -gt 0 ]]; then
  _pk=()
  while IFS= read -r _p; do [[ -n "$_p" ]] && _pk+=("$_p"); done <<< "$(jq -r '.[]' <<< "$REMOVE")"
  # left -> the packages to remove that require-dev still lists.
  left() { jq -c --argjson rm "$REMOVE" '[(."require-dev" // {}) | keys[] | select(. as $k | $rm | index($k))]' composer.json 2> /dev/null || printf '%s' "$REMOVE"; }
  log_step "ddev composer remove --dev --minimal-changes --no-interaction ${_pk[*]}"
  _rc=0; ddev composer remove --dev --minimal-changes --no-interaction "${_pk[@]}" >&2 < /dev/null || _rc=$?
  if [[ "$_rc" != "0" && "$(left)" == "$REMOVE" ]]; then
    log_warn "Composer changed nothing (before 2.7 it has no --minimal-changes); retrying without it."
    _rc=0; ddev composer remove --dev --no-interaction "${_pk[@]}" >&2 < /dev/null || _rc=$?
  fi
  if [[ "$_rc" != "0" && "$(left)" != "[]" ]]; then
    log_err "Composer could not remove the toolchain (see its output above); composer.json is as Composer left it."
    STATUS="composer-failed"; emit; exit 1
  fi
  STILL="$(jq -c --argjson rm "$REMOVE" '[((.packages // []) + (."packages-dev" // []))[].name | select(. as $k | $rm | index($k))] | unique' composer.lock 2> /dev/null || printf '[]')"
  [[ "$STILL" == "[]" ]] || log_info "Still installed, as dependencies of packages your site requires: $(jq -r 'join(", ")' <<< "$STILL")."
fi
# A plugin that stays installed keeps an answer in allow-plugins: without one,
# every later non-interactive Composer command of the site stops on it.
UNSET="$(jq -c --argjson s "$STILL" 'map(select(. as $k | $s | index($k) | not))' <<< "$UNSET")"
while IFS= read -r _p; do
  [[ -n "$_p" ]] || continue
  ddev composer config --no-plugins --unset "allow-plugins.$_p" > /dev/null 2>&1 < /dev/null \
    || log_warn "Could not unset allow-plugins.$_p."
done <<< "$(jq -r '.[]' <<< "$UNSET")"
if [[ "$n_rm" -gt 0 ]]; then
  # The answers the site had (true or false) that composer remove dropped, and
  # a yes for a plugin drupilot allowed that stays installed.
  while IFS=$'\t' read -r _p _v; do
    [[ -n "$_p" ]] || continue
    if ddev composer config --no-plugins "allow-plugins.$_p" "$_v" > /dev/null 2>&1 < /dev/null; then
      RESTORED="$(jq -c --arg p "$_p" '. + [$p]' <<< "$RESTORED")"
    else
      log_warn "Could not put allow-plugins.$_p back: run 'ddev composer config --no-plugins allow-plugins.$_p $_v'."
    fi
  done <<< "$(jq -r --argjson c "$CUR" --argjson o "$O" --argjson s "$STILL" '
    (.config["allow-plugins"] // {}) as $now
    | if ($now | type) != "object" or ($c.allow_plugins | type) != "object" then empty
      else $c.allow_plugins | to_entries[] | select(.key as $k | ($now | has($k) | not)
        and ((($o.allow_plugins | type) == "object" and ($o.allow_plugins | has($k))) or ($s | index($k))))
        | [.key, (.value | tostring)] | @tsv end' composer.json 2> /dev/null || true)"
  [[ "$RESTORED" == "[]" ]] || log_info "Put back in allow-plugins (composer remove drops them): $(jq -r 'join(", ")' <<< "$RESTORED")."
fi
if [[ "$n_rc" -gt 0 ]]; then
  # The constraints alone: the versions of composer.lock stay, only its hash
  # of composer.json is written again. Undone when Composer does not agree.
  cp composer.json composer.json.drupilot.bak; [[ ! -f composer.lock ]] || cp composer.lock composer.lock.drupilot.bak
  _pk=(); while IFS= read -r _p; do [[ -n "$_p" ]] && _pk+=("$_p"); done <<< "$(jq -r '.[] | "\(.name):\(.constraint)"' <<< "$RCON")"
  if ddev composer require --dev --no-update --no-interaction "${_pk[@]}" > /dev/null 2>&1 < /dev/null \
     && ddev composer update --lock --no-install --no-interaction > /dev/null 2>&1 < /dev/null; then
    log_info "Put back your site's constraints: $(jq -r 'map("\(.name) \(.constraint)") | join(", ")' <<< "$RCON")."
  else
    mv -f composer.json.drupilot.bak composer.json; [[ ! -f composer.lock.drupilot.bak ]] || mv -f composer.lock.drupilot.bak composer.lock
    log_warn "Could not put back your site's constraints ($(jq -r 'map("\(.name) \(.constraint)") | join(", ")' <<< "$RCON")): the versions drupilot pinned stay."
    RCON="[]"
  fi
  rm -f composer.json.drupilot.bak composer.lock.drupilot.bak
fi
while IFS= read -r _f; do
  [[ -n "$_f" ]] || continue
  case "$_f" in */) rm -rf "${ROOT:?}/${_f%/}";; *) rm -f "${ROOT:?}/$_f";; esac
done <<< "$(jq -r '.[]' <<< "$CFG")"
[[ "$SNAP" == "0" ]] || [[ "$n_rm" -eq 0 && "$n_un" -eq 0 && "$n_rc" -eq 0 ]] || rm -f "$ORIGIN"
log_ok "drupilot's toolchain is out of $ROOT$([[ "$n_cfg" -eq 0 ]] || printf ' (and %s config(s))' "$n_cfg")."
if jq -e 'index(".ddev/config.testing.yaml") != null' <<< "$CFG" > /dev/null; then
  log_info "Run 'ddev restart' so the web container drops the testing variables."
fi
STATUS="removed"; emit
exit 0
