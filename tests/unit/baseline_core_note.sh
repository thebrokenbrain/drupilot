#!/usr/bin/env bash
# port-report.sh names the core the pre-port test baseline ran on, and on your
# own site already on the target major (the 1.3 site test: its baseline was
# taken after the core update) says that what the update broke shows as
# "fixed by the port", not as a regression; a test-bed drupilot built only
# names the core.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
R="$T_TMP/site"; S="$R/web/modules/custom/m"
mkdir -p "$R/web/core/lib" "$S"
printf '<?php\n' > "$R/web/core/lib/Drupal.php"
printf '{"require": {"drupal/core-recommended": "^12"}}\n' > "$R/composer.json"
printf 'name: m\ntype: module\ncore_version_requirement: ^11.5 || ^12\n' > "$S/m.info.yml"
SD="$(project_state_dir "$S")"
jq -n '{preservation: "verified", status: "passed", type: "all", tests: [],
        baseline: {taken_at: "2026-12-15T11:24:09Z", regressions: [], not_baselined: [], pre_existing: [],
                   fixed: ["Drupal\\Tests\\m\\Kernel\\T::testIt"], same_code: false}}' > "$SD/last-test.json"
jq -n '{source: "run", core_version: "12.0.0", tests: []}' > "$SD/test-baseline.json"
report() { t_run env CLAUDE_PLUGIN_ROOT="$T_REPO" DRUPILOT_TARGET_MAJOR=12 "$T_SH" "$T_REPO/scripts/analysis/port-report.sh" --subject "$S"; cat "$(cat "$T_OUT")" 2> /dev/null; }
assert_match "your own site on the target major: the update's breakage counts as fixed" "$(report)" \
  'The baseline ran on Drupal 12\.0\.0, the target major: what the core update itself broke shows here as fixed by the port'
printf '{"drupilot_testbed": {"created_by": "ddev-up.sh"}}\n' > "$R/.drupilot.json"
assert_match "a test-bed drupilot built: only the core" "$(report)" 'The baseline ran on Drupal 12\.0\.0, before the port\._'
jq -n '{source: "run", core_version: "11.5.0", tests: []}' > "$SD/test-baseline.json"; rm -f "$R/.drupilot.json"
assert_match "a baseline on the old core: only the core" "$(report)" 'The baseline ran on Drupal 11\.5\.0, before the port\._'
t_done
