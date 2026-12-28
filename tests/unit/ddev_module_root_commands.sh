#!/usr/bin/env bash
# ddev-add-ons.sh --contrib on a whole site removes the add-on's commands for a
# module at the repo root (poser, symlink-project, expand-composer-json) while
# they are the add-on's own; an edited one, the other commands and the config
# with the tests' environment stay; with a module at the root nothing goes.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
mkdir -p "$T_TMP/bin"
cat > "$T_TMP/bin/ddev" <<'S'
#!/bin/sh
case "$1 $2" in
  "add-on list") printf '{"raw":[{"Name":"ddev-drupal-contrib","Version":"1.1.0"}]}\n';;
  "describe "*) printf '{"raw":{"status":"running"}}\n';;
  "version "*|"--version "*|"-v "*) printf 'ddev version v1.25.0\n';;
esac
exit 0
S
printf '#!/bin/sh\nexit 0\n' > "$T_TMP/bin/docker"; chmod +x "$T_TMP/bin/"*
site() {  # site DIR -> a project with the add-on installed
  mkdir -p "$1/web/core/lib" "$1/.ddev/commands/web" "$1/.ddev/addon-metadata/ddev-drupal-contrib"
  printf 'name: x\ndocroot: web\n' > "$1/.ddev/config.yaml"; printf '{"name":"x/y"}\n' > "$1/composer.json"
  printf 'name: ddev-drupal-contrib\nversion: 1.1.0\n' > "$1/.ddev/addon-metadata/ddev-drupal-contrib/manifest.yaml"
  printf '#ddev-generated\nweb_environment:\n  - SIMPLETEST_BASE_URL=http://web\n' > "$1/.ddev/config.contrib.yaml"
  for c in poser symlink-project expand-composer-json phpunit phpcs; do printf '#!/bin/bash\n#ddev-generated\n' > "$1/.ddev/commands/web/$c"; done
}
run() { t_run env PATH="$T_TMP/bin:$PATH" "$T_SH" "$T_REPO/scripts/env/ddev-add-ons.sh" --contrib --dir "$1"; }
left() { (cd "$1/.ddev/commands/web" && printf '%s\n' * | LC_ALL=C sort | tr '\n' ' '); }
A="$T_TMP/a"; site "$A"; printf '#!/bin/bash\n# mine\n' > "$A/.ddev/commands/web/poser"
run "$A"
assert_eq "a whole site: the generated ones go, an edited one and the others stay" "$T_RC|$(left "$A")" "0|phpcs phpunit poser "
assert_match "  the tests' environment stays" "$(cat "$A/.ddev/config.contrib.yaml")" 'SIMPLETEST_BASE_URL'
B="$T_TMP/b"; site "$B"; printf 'name: M\ntype: module\n' > "$B/m.info.yml"
run "$B"
assert_eq "a module at the repo root: every command stays" "$T_RC|$(left "$B")" "0|expand-composer-json phpcs phpunit poser symlink-project "
t_done
