#!/usr/bin/env bash
# lint-extension-metadata.sh services-class: a reference to a service of a core
# module the installed core no longer defines (the 1.1 site test:
# user.toolbar_link_builder moved to toolbar in 11.5, and the lint said
# nothing). Optional references, ids core's PHP registers, contrib ids and
# comments are left alone; without a core nothing is judged.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
C="$T_TMP/site/web/core"; M="$T_TMP/site/web/modules/custom/m"
mkdir -p "$C/lib" "$C/modules/user/src" "$M"
printf '<?php\n' > "$C/lib/Drupal.php"
printf 'services:\n  current_user:\n    class: X\n' > "$C/core.services.yml"
printf 'services:\n  user.auth:\n    class: X\n' > "$C/modules/user/user.services.yml"
printf '<?php\n$c->register("user.from_php");\n' > "$C/modules/user/src/UserServiceProvider.php"
printf 'name: M\ntype: module\ncore_version_requirement: ^11\n' > "$M/m.info.yml"
cat > "$M/m.services.yml" <<'Y'
services:
  # arguments: ['@user.commented']
  m.a:
    class: Drupal\other\A
    arguments: ['@current_user', '@user.auth', "@user.gone", '@?user.optional']
  m.b:
    class: Drupal\other\B
    arguments:
      - '@user.from_php'
      - '@address.repository'
      - '@user.mine'
  user.mine:
    class: Drupal\other\C
Y
L="$T_REPO/scripts/analysis/lint-extension-metadata.sh"
t_run "$T_SH" "$L" --subject "$M" --core-dir "$C" --checks services-class --no-write --json
assert_eq "only the service core lost is reported" "$(jq -c '[.findings[] | [.severity, .file, .line, (.message | capture("@(?<i>[a-z_.]+)").i)]]' "$T_OUT")" \
  '[["error","m.services.yml",5,"user.gone"]]'
rm -rf "$C"
t_run "$T_SH" "$L" --subject "$M" --checks services-class --no-write --json
assert_eq "no core: nothing is judged" "$(jq -c '.findings | length' "$T_OUT")" 0
t_done
