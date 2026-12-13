#!/usr/bin/env bash
# PHPStan and the functions of core's include files (the 1.1 site test:
# node_mass_update(), in node.admin.inc, read "Function node_mass_update not
# found." and no deprecation). run-phpstan.sh adds the include files of core
# modules that define a function the subject calls to scanFiles, in a config of
# its own that includes the root's phpstan.neon; a subject that calls none runs
# with the root's config, as before. Docker-free: a stub phpstan keeps its
# arguments. Also: a theme without PHP, and its base theme as a dependency.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
export DRUPILOT_TARGET_MAJOR=11 DRUPILOT_DETERMINISTIC=false

R="$T_TMP/root"; M="$R/web/modules/custom/m"; C="$R/web/core"
mkdir -p "$M/src" "$C/lib" "$C/modules/node/tests" "$C/modules/locale" "$R/vendor/bin"
printf "<?php\nclass Drupal {\n  const VERSION = '11.5.0';\n}\n" > "$C/lib/Drupal.php"
printf '{"name":"x/root","require":{"drupal/core-recommended":"^11"}}\n' > "$R/composer.json"
printf '<?php\nfunction node_mass_update(array $nodes) {}\n' > "$C/modules/node/node.admin.inc"
printf '<?php\nfunction node_mass_update() {}\n' > "$C/modules/node/tests/fake.inc"
printf '<?php\nfunction locale_translate_batch_build() {}\n' > "$C/modules/locale/locale.bulk.inc"
printf 'name: m\ntype: module\ncore_version_requirement: ^11\n' > "$M/m.info.yml"
cat > "$R/vendor/bin/phpstan" <<EOF
#!/bin/sh
echo "\$*" > "$T_TMP/args"
echo '{"totals":{"errors":0,"file_errors":0},"files":{},"errors":[]}'
EOF
# run-phpstan.sh asks for php or composer, which the CI containers do not have.
mkdir -p "$T_TMP/stubs"
printf '#!/bin/sh\necho "PHP 8.3.0 (cli)"\n' > "$T_TMP/stubs/php"
printf '#!/bin/sh\necho "Composer version 2.8.0 2025-01-01 00:00:00"\n' > "$T_TMP/stubs/composer"
chmod +x "$R/vendor/bin/phpstan" "$T_TMP/stubs/php" "$T_TMP/stubs/composer"
PATH="$T_TMP/stubs:$PATH"; export PATH
ps_() { t_run "$T_SH" "$T_REPO/scripts/analysis/run-phpstan.sh" --subject "$M" --json; }
conf() { sed -n 's/.*--configuration \([^ ]*\).*/\1/p' "$T_TMP/args"; }
W="$R/.drupilot/phpstan-include-files.neon"

printf '<?php\nfunction m_x() {\n  node_load_multiple_x([]);\n}\n' > "$M/m.module"
printf 'parameters:\n  level: 2\n' > "$R/phpstan.neon"
ps_
assert_eq "no function of an include file: the root's phpstan.neon" "$T_RC|$(conf)" "0|phpstan.neon"
assert_eq "  and no config of drupilot's" "$([[ -e "$W" ]] && echo written || echo none)" "none"
printf '<?php\nfunction m_x() {\n  node_mass_update ([1]);\n}\n' > "$M/m.module"
ps_
assert_eq "node_mass_update(): drupilot's config" "$T_RC|$(conf)" "0|.drupilot/phpstan-include-files.neon"
assert_eq "  it includes the root's and scans the one file that defines it" "$(tr '\n' '|' < "$W")" \
  "includes:|  - ../phpstan.neon|parameters:|  scanFiles:|    - ../web/core/modules/node/node.admin.inc|"
rm -f "$R/phpstan.neon"
ps_
assert_eq "no phpstan.neon at the root: nothing to include" "$T_RC|$(conf)|$(sed -n '1p' "$W")" "0|.drupilot/phpstan-include-files.neon|parameters:"

# A theme of templates and CSS alone (the 1.1 site test: acme_front stopped its
# assessment and its port): PHPStan exits 1 with "No files found to analyse".
TH="$R/web/themes/custom/t"; mkdir -p "$TH/templates"
printf 'name: T\ntype: theme\nbase theme: stark\ncore_version_requirement: ^11\n' > "$TH/t.info.yml"
printf '<p>x</p>\n' > "$TH/templates/a.html.twig"
printf '#!/bin/sh\necho " [ERROR] No files found to analyse." >&2\nexit 1\n' > "$R/vendor/bin/phpstan"
M="$TH"; ps_
assert_eq "a theme without PHP: clean, exit 0" "$T_RC|$(jq -c '[.totals.file_errors, .files, .drupilot.status]' "$T_OUT")" '0|[0,{},"clean"]'
printf '<?php\n' > "$TH/t.theme"; ps_
assert_eq "  a theme with PHP that PHPStan did not find: still a crash" "$T_RC|$(jq -r .drupilot.status "$T_OUT")" "3|crashed"

# Its base theme is a declared dependency: no undeclared-deps finding.
B="$R/web/themes/custom/b"; mkdir -p "$B"
printf "name: B\ntype: theme\nbase theme: false\ncore_version_requirement: ^11\n" > "$B/b.info.yml"
printf 'x:\n  css: {}\n' > "$B/b.libraries.yml"; printf 'y:\n  dependencies:\n    - b/x\n' > "$TH/t.libraries.yml"
und() { t_run "$T_SH" "$T_REPO/scripts/analysis/lint-extension-metadata.sh" --subject "$TH" --set-dir "$R/web/themes/custom" --checks undeclared-deps --no-write --json; jq -c '[.findings[] | select(.severity != "info") | .check]' "$T_OUT"; }
assert_eq "a library of another theme: reported" "$(und)" '["undeclared-deps"]'
printf "name: T\ntype: theme\n'base theme': 'b'\ncore_version_requirement: ^11\n" > "$TH/t.info.yml"
assert_eq "  of its base theme: not" "$(und)" "[]"
t_done
