#!/usr/bin/env bash
# rector_json_drop_idle (scripts/lib/toolchain.sh): drupal-rector's
# ProtectedStaticModulesPropertyRector returns every $modules property, so
# Rector lists it as applied to a test it did not change (site test,
# acme_links). It is dropped there and kept where it did change the property,
# or where it is the only rule; other rules and other reports are untouched.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
IDLE='DrupalRector\Drupal9\Rector\Property\ProtectedStaticModulesPropertyRector'
OTHER='Rector\Php80\Rector\Class_\AnnotationToAttributeRector'
rep() { jq -n --arg d "$1" --args '{totals: {changed_files: 1}, file_diffs: [{file: "a.php", diff: $d, applied_rectors: $ARGS.positional}]}' "${@:2}"; }
rules() { rector_json_drop_idle "$1" | jq -c '[.file_diffs[0].applied_rectors[] | split("\\") | last]'; }
ANN="$(printf '%s\n' '--- Original' '+++ New' '@@ -1,3 +1,3 @@' '- * @group x' "+#[Group('x')]" '   protected static $modules = [];')"
PUB="$(printf '%s\n' '--- Original' '+++ New' '@@ -1,3 +1,3 @@' '-  public static $modules = [];' '+  protected static $modules = [];')"
TYP="$(printf '%s\n' '@@ -1 +1 @@' '-  public static array $modules = [];' '+  protected static array $modules = [];')"
assert_eq "the property only in the context of the diff: the rule goes" "$(rules "$(rep "$ANN" "$IDLE" "$OTHER")")" '["AnnotationToAttributeRector"]'
assert_eq "the property changed: it stays" "$(rules "$(rep "$PUB" "$IDLE" "$OTHER")")" '["ProtectedStaticModulesPropertyRector","AnnotationToAttributeRector"]'
assert_eq "  typed too" "$(rules "$(rep "$TYP" "$IDLE" "$OTHER")")" '["ProtectedStaticModulesPropertyRector","AnnotationToAttributeRector"]'
assert_eq "the only rule: it stays" "$(rules "$(rep "$ANN" "$IDLE")")" '["ProtectedStaticModulesPropertyRector"]'
assert_json_eq "the rest of the report is the same" "$(rector_json_drop_idle "$(rep "$ANN" "$IDLE" "$OTHER")" | jq -c 'del(.file_diffs[0].applied_rectors)')" \
  "$(rep "$ANN" "$IDLE" "$OTHER" | jq -c 'del(.file_diffs[0].applied_rectors)')"
assert_eq "not a report: printed as it is" "$(rector_json_drop_idle 'PHP Fatal error: x')|$(rector_json_drop_idle '')" "PHP Fatal error: x|"
assert_eq "run-rector.sh reads its report through it" "$(grep -c 'RECTOR_RAW="\$(rector_json_drop_idle "\$RECTOR_RAW")"' "$T_REPO/scripts/analysis/run-rector.sh")" "1"
t_done
