#!/usr/bin/env bash
# check-port-safety.sh hook-not-collected (ADR 0034): core 12 reads procedural
# hooks from the extension's .module, .profile, .install and .theme files only
# (seen at runtime in the lab: a hook_token_info() in <module>.tokens.inc runs
# on 11.5.0 and not on 12.0.0). An error for a hook in any other file and for
# hook_hook_info() / hook_module_implements_alter(); silent for helpers, the
# install-time hooks, *.api.php, class files and a range below Drupal 12.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
export CLAUDE_PLUGIN_ROOT="$T_REPO"
PS="$T_REPO/scripts/analysis/check-port-safety.sh"
M="$T_TMP/m"; mkdir -p "$M/includes" "$M/src" "$M/sub"
printf 'name: M\ntype: module\ncore_version_requirement: ^11.3 || ^12\n' > "$M/m.info.yml"
printf 'name: Sub\ntype: module\ncore_version_requirement: ^11.3 || ^12\n' > "$M/sub/sub.info.yml"
doc() { printf '/**\n * Implements hook_%s().\n */\n%sfunction %s() {}\n\n' "$1" "${3:-}" "$2"; }
{ printf '<?php\n\n'; doc help m_help; doc hook_info m_hook_info; doc module_implements_alter m_module_implements_alter; } > "$M/m.module"
{ printf '<?php\n\n'; doc module_implements_alter sub_module_implements_alter '#[LegacyModuleImplementsAlter]'$'\n'; doc cron sub_cron; } > "$M/sub/sub.module"
{ printf '<?php\n\n'; doc views_data m_views_data; printf '/**\n * A helper.\n */\nfunction m_helper() {}\n'; } > "$M/m.views.inc"
{ printf '<?php\n\n'; doc update_N m_update_9001; doc schema m_schema; doc form_alter m_form_alter; } > "$M/includes/m.extra.inc"
{ printf '<?php\n\n'; doc thing_info hook_thing_info; } > "$M/m.api.php"
{ printf '<?php\n\n'; doc install m_install; doc requirements m_requirements; } > "$M/m.install"
{ printf '<?php\nnamespace Drupal\\m;\n'; doc cron helper; } > "$M/src/Thing.php"

t_run "$T_SH" "$PS" --subject "$M" --no-diff --checks hook-not-collected --json
assert_eq "the hooks Drupal 12 does not run, all errors" \
  "$T_RC|$(jq -c '[.findings[] | [.file, .line, .severity]] | sort' "$T_OUT")" \
  '3|[["includes/m.extra.inc",16,"error"],["m.module",11,"error"],["m.module",16,"error"],["m.views.inc",6,"error"]]'
assert_match "the message says where to move it" "$(jq -r '[.findings[] | select(.file == "m.views.inc")][0].message' "$T_OUT")" 'hook_views_data\(\).*Move it into the \.module'
t_run env DRUPILOT_TARGET_MAJOR=11 "$T_SH" "$PS" --subject "$M" --no-diff --checks hook-not-collected --core-req '^10 || ^11' --json
assert_eq "a range below Drupal 12, target 11: nothing" "$T_RC|$(jq '.findings | length' "$T_OUT")" "0|0"
t_run env DRUPILOT_TARGET_MAJOR=12 "$T_SH" "$PS" --subject "$M" --no-diff --checks hook-not-collected --core-req '^10 || ^11' --json
assert_eq "target 12 turns it on whatever the range says" "$T_RC|$(jq '.findings | length' "$T_OUT")" "3|4"
t_done
