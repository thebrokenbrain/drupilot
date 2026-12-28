#!/usr/bin/env bash
# One frozen plan per module of a Drupal root (ADR 0036): planning a second
# module moves the first one's plan to .upgrade_plans, in one write; each module
# reuses, refreezes and reads its own (plan_get_own, plan_for_subject,
# plan_frozen_hash, drupilot.sh plan show), never the other's; a root with one
# module has the lock it always had; a plan an older drupilot froze wins over
# the kept one; a site's worth of plans fits; the lock matches its schema.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
DRUPILOT_VERSION_DATA_DIR="$T_REPO/tests/fixtures/data-snapshots/$(jq -r .data_hash "$T_REPO/tests/golden/plans/golden.json")"
export DRUPILOT_VERSION_DATA_DIR
UP="$T_REPO/scripts/analysis/upgrade-path.sh"
R="$T_TMP/bed"; mkdir -p "$R/web/core/lib" "$R/web/modules/custom"
printf '{"require": {"drupal/core-recommended": "^11"}}\n' > "$R/composer.json"
printf '<?php\n' > "$R/web/core/lib/Drupal.php"
A="$R/web/modules/custom/legacy_widgets"; B="$R/web/modules/custom/d9_module"
cp -R "$T_REPO/tests/fixtures/legacy_widgets" "$A"; cp -R "$T_REPO/tests/fixtures/d9_module" "$B"
L="$(lock_path "$R")"
up() { t_run "$T_SH" "$UP" "$@" --json; }

up --subject "$A" --strategy keep-previous --freeze; PA="$(t_out)"
assert_eq "one module: no upgrade_plans key" "$T_RC|$(jq -c 'has("upgrade_plans")' "$L")" "0|false"
HA="$(jq -r .upgrade_plan_hash "$L")"
up --subject "$B" --strategy target-only --freeze; PB="$(t_out)"
assert_eq "a second module: both plans are there" "$T_RC|$(jq -c '[.upgrade_plan.subject.machine_name, (.upgrade_plans | keys)]' "$L")" '0|["d9_module",["legacy_widgets"]]'
assert_eq "  the first one whole, with its phase and hash" "$(jq -c '.upgrade_plans.legacy_widgets | [(keys | sort), .upgrade_plan_phase, .upgrade_plan_hash]' "$L")" \
  '[["data_hash","upgrade_plan","upgrade_plan_hash","upgrade_plan_phase"],"draft","'"$HA"'"]'
assert_eq "  as it was printed" "$(plan_frozen "$R" legacy_widgets)" "$PA"
assert_eq "plan_get_own: each module's own range" "$(plan_get_own "$A" .range.constraint)|$(plan_get_own "$B" .range.constraint)" "^10 || ^11|^11"
assert_eq "plan_get ROOT: the plan frozen last" "$(plan_get .range.constraint "$R")" "^11"
assert_eq "plan_for_subject: each module's own" "$(plan_for_subject "$R" "$A" | jq -S .)|$(plan_for_subject "$R" "$B" | jq -S .)" "$PA|$PB"
assert_eq "plan_frozen_hash: each module's own" "$(plan_frozen_hash "$R" legacy_widgets)|$(plan_frozen_hash "$R" d9_module)" "$HA|$(jq -r .upgrade_plan_hash "$L")"
assert_match "drupilot.sh plan show: the first module's is frozen too" "$("$T_SH" "$T_REPO/scripts/drupilot.sh" plan show --subject "$A" 2> /dev/null | sed -n '1,2p' | tr '\n' ' ')" 'frozen, draft.*legacy_widgets'

# The mark shows which plan is reused: a fresh one never carries it.
jq '.upgrade_plans.legacy_widgets.upgrade_plan.rector.php_level = "MARK"' "$L" > "$T_TMP/l" && cp "$T_TMP/l" "$L"
cp "$L" "$T_TMP/before"
up --subject "$A" --strategy keep-previous --freeze
assert_eq "back to the first module: its frozen plan is reused" "$T_RC|$(jq -r .rector.php_level "$T_OUT")" "0|MARK"
assert_file_eq "  and nothing is written" "$L" "$T_TMP/before"
up --subject "$A" --strategy keep-previous --phase final --freeze
assert_eq "its final plan takes the place, the other's is kept" \
  "$T_RC|$(jq -c '[.upgrade_plan.subject.machine_name, .upgrade_plan_phase, (.upgrade_plans | map_values(.upgrade_plan_phase))]' "$L")" '0|["legacy_widgets","final",{"d9_module":"draft"}]'
assert_eq "  byte for byte" "$(plan_frozen "$R" d9_module)" "$PB"
up --subject "$A" --strategy target-only --phase final --php 8.4
assert_eq "the final guard compares with the module's own plan" "$T_RC" "2"
assert_eq "a module with no plan gets none" "$(mkdir -p "$R/web/modules/custom/c"; printf 'name: c\ntype: module\n' > "$R/web/modules/custom/c/c.info.yml"; plan_get_own "$R/web/modules/custom/c" .range.constraint)|$(plan_frozen "$R" c)" "|"
assert_exit "plan_get returns 1 for it" 1 plan_get .range.constraint "$R" c
assert_eq "lock_show: one line of facts per other plan" "$(lock_show "$R" | jq -c '.upgrade_plans.d9_module | [.phase, .range, .target]')" '["draft","^11",11]'
assert_eq "the lock matches its schema" "$(jq -n -r --slurpfile s "$T_REPO/schemas/lock.schema.json" --slurpfile d "$L" '$s[0].properties.upgrade_plans as $p | $d[0].upgrade_plans | to_entries[] | [(.key | test($p.propertyNames.pattern)), (($p.additionalProperties.required - (.value | keys)) == [])] | all')" "true"

# An older drupilot writes upgrade_plan alone: the newest plan of the module.
jq '.upgrade_plan = (.upgrade_plans.d9_module.upgrade_plan | .range.constraint = "^11.3")' "$L" > "$T_TMP/l" && cp "$T_TMP/l" "$L"
assert_eq "upgrade_plan wins over an older kept plan of its module" "$(plan_get_own "$B" .range.constraint)" "^11.3"
plan_freeze "$(plan_frozen "$R" d9_module)" draft "$R"
assert_eq "  and the next freeze leaves one of them" "$(jq -c '[.upgrade_plan.subject.machine_name, .upgrade_plans]' "$L")" '["d9_module",null]'

# 60 modules: more than one command argument can hold on Linux (128 KiB).
S="$T_TMP/site"; mkdir -p "$S"; i=1; ok=1
while [ "$i" -le 60 ]; do
  plan_freeze "$(printf '%s' "$PA" | jq -c --arg m "m$i" --argjson i "$i" '.subject.machine_name = $m | .range.floor = "\($i)"')" draft "$S" || ok=0
  i=$((i + 1))
done
assert_eq "60 plans in one lock, each its own" \
  "$ok|$(jq -c '[(.upgrade_plans | length), ([.upgrade_plans | to_entries[] | select(.key != "m" + .value.upgrade_plan.range.floor)] | length)]' "$(lock_path "$S")")|$(plan_get .range.floor "$S" m1)$(plan_get .range.floor "$S" m60)" "1|[59,0]|160"
t_done
