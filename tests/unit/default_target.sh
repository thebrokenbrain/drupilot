#!/usr/bin/env bash
# The default target major (ADR 0034): 12; the major a root already runs while
# it is supported (a Drupal 11 site, a test-bed drupilot 1.0 built); never one
# without a stable release; and what follows from it: the PHP target, the
# constraint, the test-bed. Also --target N.M, the update inside one major.
set -euo pipefail
# shellcheck source=../lib/assert.sh
. "$(cd "$(dirname "$0")/../lib" && pwd)/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_REPO/scripts/lib/common.sh"
FX="$T_REPO/tests/fixtures"
RW="$T_REPO/scripts/env/resolve-workspace.sh"

# root DIR VERSION -> a stub Drupal root.
root() {
  mkdir -p "$1/web/core/lib" "$1/web/modules/custom" "$1/.ddev"
  printf "<?php\nclass Drupal {\n  const VERSION = '%s';\n}\n" "$2" > "$1/web/core/lib/Drupal.php"
  printf '{"require":{"drupal/core-recommended":"^%s"}}\n' "${2%%.*}" > "$1/composer.json"
  : > "$1/.ddev/config.yaml"
  cp -R "$FX/d11_for_d12" "$1/web/modules/custom/"
}
# of PATH -> "T P constraint" for a subject.
of() { ( cd "$1" && printf '%s %s %s' "$(subject_target_major "$1")" "$(resolve_php_target "$1")" "$(DRUPILOT_PROJECT_DIR="$(find_drupal_root "$1" || true)" resolve_drupal_target)" ); }

mkdir -p "$T_TMP/loose"; cp -R "$FX/legacy_widgets" "$T_TMP/loose/"
assert_eq "a loose module: 12, at 12's PHP" "$(of "$T_TMP/loose/legacy_widgets")" "12 8.5 ^12"
root "$T_TMP/s11" 11.4.2; root "$T_TMP/s12" 12.0.0; root "$T_TMP/s10" 10.6.1
S=web/modules/custom/d11_for_d12
assert_eq "in a Drupal 11 site: 11" "$(of "$T_TMP/s11/$S")" "11 8.3 ^11"
assert_eq "in a Drupal 12 site: 12" "$(of "$T_TMP/s12/$S")" "12 8.5 ^12"
assert_eq "in an end-of-life Drupal 10 site: 12" "$(of "$T_TMP/s10/$S")" "12 8.5 ^12"
assert_eq "DRUPILOT_TARGET_MAJOR wins in the Drupal 11 site" "$(DRUPILOT_TARGET_MAJOR=12 of "$T_TMP/s11/$S")" "12 8.5 ^12"
assert_eq "DRUPILOT_DRUPAL_TARGET names it too" "$(DRUPILOT_DRUPAL_TARGET=^11 of "$T_TMP/loose/legacy_widgets")" "11 8.3 ^11"
assert_eq "an explicit PHP target wins" "$(DRUPILOT_PHP_TARGET=8.4 of "$T_TMP/s11/$S")" "11 8.4 ^11"
assert_eq "suggested in the Drupal 11 site for a module that admits 11: 12" "$(suggest_target_major "$T_TMP/s11/$S")" "12"
OLD="$FX/data-snapshots/$(jq -r .data_hash "$T_REPO/tests/golden/findings/golden.json")"
assert_eq "while 12 is a pre-release: 11" "$(DRUPILOT_VERSION_DATA_DIR="$OLD" default_target_major "$T_TMP/loose")" "11"

# A module drupilot 1.0 moved into its -d11 test-bed is still found there.
root "$T_TMP/loose/d11_for_d12-d11" 11.5.0
assert_eq "a moved module is found in its Drupal 11 test-bed" "$(subject_project_root "$T_TMP/loose/d11_for_d12")" "$T_TMP/loose/d11_for_d12-d11"
# A copied one pins the test-bed next to its info.yml.
cp -R "$FX/d11_for_d12" "$T_TMP/pinned"
printf '{"DRUPILOT_WORKSPACE_DIR":"%s"}\n' "$T_TMP/loose/d11_for_d12-d11" > "$T_TMP/pinned/.drupilot.json"
assert_eq "a copy's pinned test-bed keeps Drupal 11" "$(subject_target_major "$T_TMP/pinned")" "11"

# A frozen plan's PHP is the one every report names.
DRUPILOT_PROJECT_DIR="$T_TMP/s12" lock_set_json .upgrade_plan '{"target":{"major":12},"php":{"final":"8.6"}}'
assert_eq "the frozen plan's php.final, not the configured default" "$(resolve_php_target "$T_TMP/s12/$S")" "8.6"

# --- the update to the newest minor: --target 11.5 ----------------------------
NEWEST="$(target_released_minor 11)"
rw() { t_run "$T_SH" "$RW" --subject "$T_TMP/$1/$S" --target "$2" --json; jq -c '[.in_place_ok, .behind_minor]' "$T_OUT"; }
assert_eq "an 11.4 site, target 11: in place, and behind" "$(rw s11 11)" "[true,\"$NEWEST\"]"
assert_eq "an 11.4 site, target 11.5: a test-bed" "$(rw s11 11.5)" "[false,\"$NEWEST\"]"
assert_eq "an 11.4 site, target 11.4: in place" "$(rw s11 11.4)" "[true,\"$NEWEST\"]"
assert_eq "a site on the newest 12: not behind" "$(rw s12 12)" "[true,null]"
t_run env DRUPILOT_WORKSPACE_DIR="$T_TMP/bed115" "$T_SH" "$RW" --subject "$T_TMP/s11/$S" --target 11 --json
assert_eq "an 11.4 site with a workspace: the workspace, also for the major alone (ddev-up.sh)" \
  "$(jq -c '[.loose, .drupal_root, .placement]' "$T_OUT")" "[true,\"$T_TMP/bed115\",\"copy\"]"
t_run env DRUPILOT_WORKSPACE_DIR="$T_TMP/bed12" "$T_SH" "$RW" --subject "$T_TMP/s12/$S" --target 12 --json
assert_eq "a site on the newest minor stays in place" "$(jq -c '[.loose, .drupal_root]' "$T_OUT")" "[false,\"$T_TMP/s12\"]"
t_run "$T_SH" "$RW" --subject "$T_TMP/s11/$S" --target 11.x --json
assert_eq "a malformed minor: exit 1" "$T_RC" "1"
t_run "$T_SH" "$T_REPO/scripts/analysis/upgrade-path.sh" --subject "$FX/d11_for_d12" --target 11.5 --json
assert_eq "the plan for 11.5: T 11, no hop, Rector sets" \
  "$T_RC|$(jq -c '[.target.major, .hops, (.rector.drupal_sets | length > 0), .rector.breaking_sets]' "$T_OUT")" '0|[11,[],true,[]]'
t_run "$T_SH" "$T_REPO/scripts/analysis/upgrade-path.sh" --subject "$FX/d11_for_d12" --target 11.9 --json
assert_eq "a minor that is not released: refused" "$T_RC|$(jq -r '.code' "$T_OUT")" "2|invalid-target"
t_done
