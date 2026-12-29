#!/usr/bin/env bash
# patterns.sh (the site test "El Fogon"): --files takes globs separated by
# commas or by blanks (a blank-separated list matched no file, and the pattern
# was never found), and harvest keeps the --rule a post-port fix was logged with.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
P="$T_REPO/scripts/analysis/patterns.sh"
R="$T_TMP/site"; M="$R/web/modules/custom/m"
mkdir -p "$R/web/core/lib" "$M"
printf '{"name":"x/site"}\n' > "$R/composer.json"
printf "<?php\nclass Drupal { const VERSION = '11.5.1'; }\n" > "$R/web/core/lib/Drupal.php"
printf 'name: M\ntype: module\ncore_version_requirement: ^11\n' > "$M/m.info.yml"
printf 'a:\n  dependencies:\n    - core/js-cookie\n' > "$M/m.libraries.yml"
printf '<?php\n// core/js-cookie\n' > "$M/m.module"
printf 'core/js-cookie\n' > "$M/README.md"
n=0
for f in '*.libraries.yml,*.module' '*.libraries.yml *.module' '*.libraries.yml, *.module'; do
  n=$((n + 1)); C="$T_TMP/c$n.json"
  t_run "$T_SH" "$P" add --catalog "$C" --subject "$M" --id cookie --kind other --pattern 'core/js-cookie' --files "$f" --why gone --fix other
  assert_eq "add --files '$f'" "$T_RC" "0"
  t_run "$T_SH" "$P" scan --catalog "$C" --subject "$M" --json
  assert_eq "  the scan finds it in both files, not in the README" "$(jq -c '[.. | objects | select(has("line") and has("file")) | .file] | unique' "$T_OUT")" '["m.libraries.yml","m.module"]'
done
t_run "$T_SH" "$T_REPO/scripts/analysis/log-decision.sh" --subject "$M" --kind post-port-fix --what "Table drag by element" --why "no handles" --rule "port-safety:tabledrag"
assert_eq "log-decision.sh --rule" "$T_RC" "0"
t_run "$T_SH" "$P" harvest --subject "$M" --json
assert_eq "harvest: the rule of the fix" "$(jq -c '[.[] | [.kind, .rule]]' "$T_OUT")" '[["post-port-fix","port-safety:tabledrag"]]'
t_done
