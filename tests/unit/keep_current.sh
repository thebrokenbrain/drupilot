#!/usr/bin/env bash
# recommend_core_target keep-current (CC-36): with strategy auto, a subject that
# already declares a Drupal 11-compatible range and has no BC break keeps it
# verbatim ("keep-current"); the refactor phase (a BC break) does not. The
# upgrade plan agrees (keep_current_alias).
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
DRUPILOT_VERSION_DATA_DIR="$T_REPO/tests/fixtures/data-snapshots/$(jq -r .data_hash "$T_REPO/tests/golden/plans/golden.json")"
export DRUPILOT_VERSION_DATA_DIR
m="$T_TMP/mods/keepme"; mkdir -p "$m"
printf "name: Keep me\ntype: module\ncore_version_requirement: ^10.3 || ^11 || ^12\n" > "$m/keepme.info.yml"
t_run "$T_SH" "$T_REPO/scripts/analysis/core-strategy.sh" --subject "$m" --json
assert_eq "exit" "$T_RC" "0"
assert_json_eq "strategy and requirement kept verbatim" "$(jq -c '{strategy, recommended_core_version_requirement}' "$T_OUT")" \
  '{"strategy":"keep-current","recommended_core_version_requirement":"^10.3 || ^11 || ^12"}'
t_run "$T_SH" "$T_REPO/scripts/analysis/core-strategy.sh" --subject "$m" --phase refactor --json
assert_eq "the refactor phase does not keep it" "$(jq -r .strategy "$T_OUT")" "d11-only"
printf "name: Keep me\ntype: module\ncore_version_requirement: ^10 || ^11\n" > "$m/keepme.info.yml"
t_run env DRUPILOT_CORE_TARGET_STRATEGY=keep-d10 "$T_SH" "$T_REPO/scripts/analysis/core-strategy.sh" --subject "$m" --json
assert_eq "an explicit strategy is not keep-current" "$(jq -r .strategy "$T_OUT")" "keep-d10"

# A range that names 11 only as the bound excluding it is not Drupal
# 11-compatible (training run 03, like_dislike: '>=8.9 < 11.0.0-stable' was
# kept verbatim and the plan refused it, range-excludes-bed).
printf "name: Keep me\ntype: module\ncore_version_requirement: '>=8.9 < 11.0.0-stable'\n" > "$m/keepme.info.yml"
t_run "$T_SH" "$T_REPO/scripts/analysis/core-strategy.sh" --subject "$m" --json
assert_eq "an upper bound '< 11.0.0-stable': keep-d10, '^10 || ^11'" \
  "$(jq -c '[.strategy, .recommended_core_version_requirement]' "$T_OUT")" '["keep-d10","^10 || ^11"]'
t_run "$T_SH" "$T_REPO/scripts/analysis/upgrade-path.sh" --subject "$m" --json
assert_eq "  the plan agrees" "$T_RC|$(jq -c '[.range.resolved_strategy, .range.constraint]' "$T_OUT")" '0|["keep-previous","^10 || ^11"]'
printf "name: Keep me\ntype: module\ncore_version_requirement: '>=9.3 <12'\n" > "$m/keepme.info.yml"
t_run "$T_SH" "$T_REPO/scripts/analysis/core-strategy.sh" --subject "$m" --json
assert_eq "  a range that admits 11 without naming it ('>=9.3 <12'): kept" "$(jq -r .strategy "$T_OUT")" "keep-current"

# A range pinned below the core it has to run on (the 1.1 site test: a module
# with '~11.4.0' on a site updated to the next minor had no plan at all,
# range-excludes-bed): widened to admit it, and only then.
bed="$(target_released_minor 11)"; low="11.$((${bed#*.} - 1))"
w="$T_TMP/site/web/modules/custom/pinned"; mkdir -p "$w" "$T_TMP/site/web/core/lib"
printf '{"name":"x/site","require":{"drupal/core-recommended":"^11"}}\n' > "$T_TMP/site/composer.json"
pin() { printf "name: P\ntype: module\ncore_version_requirement: %s\n" "$1" > "$w/pinned.info.yml"; }
site() { printf "<?php\nclass Drupal {\n  const VERSION = '%s.0';\n}\n" "$1" > "$T_TMP/site/web/core/lib/Drupal.php"; }
site "$bed"; pin "~$low.0"
t_run "$T_SH" "$T_REPO/scripts/analysis/core-strategy.sh" --subject "$w" --json
assert_eq "a pinned '~$low.0' on a $bed site: widened" "$(jq -c '[.strategy, .recommended_core_version_requirement]' "$T_OUT")" "[\"keep-current\",\"^$low\"]"
assert_match "  it says why" "$(jq -r '.rationale[0]' "$T_OUT")" "stops below Drupal $bed"
t_run "$T_SH" "$T_REPO/scripts/analysis/upgrade-path.sh" --subject "$w" --target 11 --json
assert_eq "  the plan resolves with it" "$T_RC|$(jq -r .range.constraint "$T_OUT")" "0|^$low"
site "$low"
t_run "$T_SH" "$T_REPO/scripts/analysis/core-strategy.sh" --subject "$w" --json
assert_eq "  on a $low site it runs there: kept" "$(jq -r .recommended_core_version_requirement "$T_OUT")" "~$low.0"
wd() { core_requirement_widen "$1" 11.5; }
assert_eq "core_requirement_widen: every form" \
  "$(wd '~11.4.3')|$(wd '>=11.2 <11.5')|$(wd '^10.3 || ~11.4.0')|$(wd '^11.4')|$(wd '^11.6')" \
  '^11.4.3|>=11.2 <11.5 || ^11.5|^10.3 || ~11.4.0 || ^11.5|^11.4|^11.6'
# The plan block carries the resolver's reason instead of leaving it to guess.
site "$bed"; pin "~$low.0"
t_run env DRUPILOT_TARGET_MAJOR=10 "$T_SH" "$T_REPO/scripts/drupilot.sh" plan show --subject "$w"
assert_match "plan show without a plan: says why" "$(t_out)" "none resolves for pinned\. The upgrade plan cannot be resolved: .*Drupal 10"

# keep_current_alias (CC-36): the keep_current fixture under auto is kept by
# both views of the decision — core-strategy's strategy keep-current, the
# upgrade plan's resolved_strategy keep-current — with the same range,
# verbatim (keep-current is an outcome, never an input of the plan).
k="$T_TMP/keep_current"; cp -R "$T_REPO/tests/fixtures/keep_current" "$k"
want="$(sed -n 's/^core_version_requirement:[[:space:]]*//p' "$k"/*.info.yml)"
t_run "$T_SH" "$T_REPO/scripts/analysis/core-strategy.sh" --subject "$k" --json
assert_eq "keep_current_alias: core-strategy keeps it" "$(jq -c '[.strategy, .recommended_core_version_requirement]' "$T_OUT")" "[\"keep-current\",\"$want\"]"
t_run "$T_SH" "$T_REPO/scripts/analysis/upgrade-path.sh" --subject "$k" --json
assert_eq "keep_current_alias: the plan keeps it" "$(jq -c '[.range.strategy, .range.resolved_strategy, .range.constraint]' "$T_OUT")" "[\"auto\",\"keep-current\",\"$want\"]"
t_run "$T_SH" "$T_REPO/scripts/analysis/upgrade-path.sh" --subject "$k" --strategy keep-current --json
assert_eq "keep_current_alias: keep-current is no input of the plan" "$T_RC|$(t_out)" "1|"
t_done
