#!/usr/bin/env bash
# Drupal 10, 11 and 12 are targets from any older major (ADR 0034), on the live
# data, with no pre-release opt-in: every source fixture S resolves a plan for
# every T >= S, with T's test-bed, its toolchain cell and the drupal-rector
# sets of every family from Drupal 8 to T - 1; a T below S and a path drupilot
# does not have (7 to 10) are refused (exit 2) with the target as the choice;
# auto keeps a supported previous major and drops an end-of-life one, and
# keep-previous still keeps it; suggest_target_major gives 12 only to a module
# that already admits 11. S = T is the update to the newest minor. The plan of every S -> T is also a golden
# (tests/golden/target-matrix/<S>-<T>.json, without its meta), computed on the
# data snapshot its golden.json pins: OD-03's new goldens, where Drupal 10 is
# end of life. Docker-free.
# Capture (only on purpose, then golden.sh --update --only target-matrix, in
# its own commit): bash tests/unit/target_matrix.sh --capture
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
export CLAUDE_PLUGIN_ROOT="$T_REPO"
UP="$T_REPO/scripts/analysis/upgrade-path.sh"
G="$T_REPO/tests/golden/target-matrix"
# Copies: no Drupal root above the checkout can leak into a plan.
FX="$T_TMP/fx"; mkdir -p "$FX"
for d in d7_minimal d8_legacy d9_module legacy_widgets d11_for_d12; do cp -R "$T_REPO/tests/fixtures/$d" "$FX/$d"; done
# A module already on Drupal 12.
cp -R "$T_REPO/tests/fixtures/d11_for_d12" "$FX/d12_module"
sed_inplace "$FX/d12_module/d11_for_d12.info.yml" 's/^core_version_requirement: .*/core_version_requirement: ^12/'
CAPTURE=0; if [[ "${1:-}" == "--capture" ]]; then CAPTURE=1; mkdir -p "$G"; fi
SNAP=""; if [[ "$CAPTURE" == "0" ]]; then SNAP="$T_REPO/tests/fixtures/data-snapshots/$(jq -r .data_hash "$G/golden.json")"; fi
plan() { local s="$1" t="$2"; shift 2; t_run env DRUPILOT_TARGET_MAJOR="$t" "$@" "$T_SH" "$UP" --subject "$FX/$s" --phase draft --json; }

while read -r fx s targets; do
  [[ -n "$fx" ]] || continue
  for t in $targets; do
    plan "$fx" "$t"
    bed="$(jq -r '.target.bed_core // ""' "$T_OUT")"
    assert_eq "$s to $t: resolves, on a Drupal $t bed" "$T_RC|$(jq -r '.source.major' "$T_OUT")|${bed%%.*}" "0|$s|$t"
    if [[ "$s" == "$t" ]]; then
      # An update to the newest minor: no hop, no breaking set, and T's own
      # sets stop at the floor's minor.
      assert_eq "  no hop, no breaking set, no set of Drupal $t past the floor" \
        "$(jq -r --argjson t "$t" '(.range.floor | split(".")[1] | tonumber) as $f
          | [(.hops | length), (.rector.breaking_sets | length),
             ([.rector.drupal_sets[] | capture("^Drupal(?<m>[0-9]+)SetList::DRUPAL_[0-9]{2}(?<n>[0-9]+)") | select((.m | tonumber) == $t) | .n | tonumber] | (max // 0) <= $f)] | join("|")' "$T_OUT")" "0|0|true"
    fi
    if [[ "$s" == "$t" && "$t" -lt 10 ]]; then continue; fi
    assert_eq "  its drupal-rector sets start at Drupal 8 and none is past Drupal $t" \
      "$(jq -r --argjson t "$t" '[.rector.drupal_sets[] | capture("^Drupal(?<m>[0-9]+)SetList") | .m | tonumber] | "\(min)|\(max <= $t)"' "$T_OUT")" "8|true"
  done
  for t in $targets; do
    if [[ "$CAPTURE" == "1" ]]; then plan "$fx" "$t"; jq -S 'del(.meta)' "$T_OUT" > "$G/$s-$t.json"; continue; fi
    plan "$fx" "$t" DRUPILOT_VERSION_DATA_DIR="$SNAP"
    jq -S 'del(.meta)' "$T_OUT" > "$T_TMP/$s-$t.json"
    assert_file_eq "  $s to $t: the plan golden" "$T_TMP/$s-$t.json" "$G/$s-$t.json"
  done
done <<'ROWS'
d8_legacy 8 10 11 12
d9_module 9 10 11 12
legacy_widgets 10 10 11 12
d11_for_d12 11 11 12
d12_module 12 12
ROWS

plan d9_module 12
assert_eq "9 to 12 is one port of three hops" "$(jq -c '.hops' "$T_OUT")" '["9-10","10-11","11-12"]'
plan d11_for_d12 10
assert_eq "11 to 10: refused, the target is the choice" "$T_RC|$(jq -r '[.code, .choices[0].tab] | join("|")' "$T_OUT")" "2|source-above-target|TARGET_MAJOR"
plan d7_minimal 10
assert_eq "7 to 10: refused, the target is the choice" "$T_RC|$(jq -r '[.code, .choices[0].tab] | join("|")' "$T_OUT")" "2|invalid-target|TARGET_MAJOR"
assert_match "  the message names the path" "$(jq -r .message "$T_OUT")" 'no upgrade path from Drupal 7 to Drupal 10'

range() { jq -r '.range.constraint' "$T_OUT"; }
plan legacy_widgets 11; assert_eq "auto for 11 drops the end-of-life Drupal 10" "$(range)" "^11"
plan legacy_widgets 11 DRUPILOT_CORE_TARGET_STRATEGY=keep-d10; assert_eq "keep-d10 for 11 still keeps it" "$(range)" "^10 || ^11"
plan legacy_widgets 12; assert_eq "auto for 12 keeps Drupal 11 from 11.4" "$(range)" "^11.4 || ^12"
plan legacy_widgets 12 DRUPILOT_CORE_TARGET_STRATEGY=target-only; assert_eq "target-only for 12" "$(range)" "^12"
plan d9_module 10; assert_eq "auto for 10" "$(range)" "^10"
plan d9_module 10 DRUPILOT_CORE_TARGET_STRATEGY=keep-previous; assert_eq "keep-previous for 10" "$(range)" "^9.5 || ^10"

assert_eq "suggest_target_major: a Drupal 10 module" "$(suggest_target_major "$T_REPO/tests/fixtures/legacy_widgets")" "12"
assert_eq "suggest_target_major: a module that admits 11" "$(suggest_target_major "$T_REPO/tests/fixtures/d11_for_d12")" "12"
assert_eq "  not while 12 is a pre-release" \
  "$(DRUPILOT_VERSION_DATA_DIR="$T_REPO/tests/fixtures/data-snapshots/$(jq -r .data_hash "$T_REPO/tests/golden/findings/golden.json")" suggest_target_major "$T_REPO/tests/fixtures/d11_for_d12")" "11"
assert_eq "target_statuses" "$(target_statuses)" "10:eol 11:supported 12:supported"
t_done
