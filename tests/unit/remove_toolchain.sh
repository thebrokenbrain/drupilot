#!/usr/bin/env bash
# remove-toolchain.sh (and toolchain_origin_snapshot, scripts/lib/toolchain.sh):
# on your own site, install-toolchain.sh keeps the site's require-dev and
# allow-plugins once, and remove-toolchain.sh takes out exactly what drupilot
# added since (the 1.3 site test left seven dev packages in the site's
# composer.json): a package the site had keeps its constraint, a plugin the
# site allowed stays, nothing changes without --yes or a terminal "yes", a
# test-bed drupilot built is refused, and without a snapshot nothing is
# removed.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
RT="$T_REPO/scripts/env/remove-toolchain.sh"
R="$T_TMP/site"; mkdir -p "$R/.ddev" "$R/web/core/lib" "$T_TMP/bin"
printf 'name: dpl-x\n' > "$R/.ddev/config.yaml"; printf '<?php\n' > "$R/web/core/lib/Drupal.php"
cat > "$T_TMP/bin/ddev" <<S
#!/bin/sh
printf '%s\n' "\$*" >> "$T_TMP/calls"
case "\$1" in describe) printf '{"raw": {"status": "running"}}\n';; esac
exit 0
S
chmod +x "$T_TMP/bin/ddev"; PATH="$T_TMP/bin:$PATH"
printf '%s\n' '{"require": {"drupal/core-recommended": "^11.5"}, "require-dev": {"drupal/core-dev": "11.5.0"},
  "config": {"allow-plugins": {"composer/installers": true}}}' > "$R/composer.json"
toolchain_origin_snapshot "$R"
F="$(toolchain_origin_file "$R")"
assert_eq "the snapshot keeps require-dev and allow-plugins" "$(jq -c '[.schema, .require_dev, .allow_plugins]' "$F")" '[1,{"drupal/core-dev":"11.5.0"},{"composer/installers":true}]'
printf '%s\n' '{"require": {"drupal/core-recommended": "^12.0"},
  "require-dev": {"drupal/coder": "9.0.1", "drupal/core-dev": "12.0.0", "phpstan/phpstan": "2.4.0", "rector/rector": "2.9.4", "behat/mink": "^1"},
  "config": {"allow-plugins": {"composer/installers": true, "phpstan/extension-installer": true, "dealerdirect/phpcodesniffer-composer-installer": true}}}' > "$R/x.json"
toolchain_origin_snapshot "$R"
assert_eq "  and is never overwritten" "$(jq -c .require_dev "$F")" '{"drupal/core-dev":"11.5.0"}'
mv "$R/x.json" "$R/composer.json"
t_run "$T_SH" "$RT" --dir "$R" --dry-run --json
assert_eq "dry-run: the packages drupilot added, the site's own kept, the plugins drupilot allowed" \
  "$T_RC|$(jq -c '[.status, .remove, .kept, .unset_plugins]' "$T_OUT")" \
  '0|["dry-run",["drupal/coder","phpstan/phpstan","rector/rector"],[{"name":"drupal/core-dev","origin":"11.5.0","now":"12.0.0"}],["dealerdirect/phpcodesniffer-composer-installer","phpstan/extension-installer"]]'
assert_eq "  Composer is not called" "$(cat "$T_TMP/calls" 2> /dev/null)" ""
t_run "$T_SH" "$RT" --dir "$R" --json
assert_eq "no terminal and no --yes: only the plan" "$T_RC|$(jq -r .status "$T_OUT")|$(cat "$T_TMP/calls" 2> /dev/null)" "0|plan|"
DRUPILOT_ASSUME_YES=1 DRUPILOT_AUTONOMOUS=true t_run "$T_SH" "$RT" --dir "$R" --json
assert_eq "  DRUPILOT_ASSUME_YES and DRUPILOT_AUTONOMOUS do not imply it" "$(jq -r .status "$T_OUT")|$(cat "$T_TMP/calls" 2> /dev/null)" "plan|"
t_run "$T_SH" "$RT" --dir "$R" --yes --json
assert_eq "--yes: composer remove, then the plugins unset" "$T_RC|$(jq -r .status "$T_OUT")|$(grep -v '^describe' "$T_TMP/calls" | tr '\n' ';')" \
  "0|removed|composer remove --dev --minimal-changes --no-interaction drupal/coder phpstan/phpstan rector/rector;composer config --no-plugins --unset allow-plugins.dealerdirect/phpcodesniffer-composer-installer;composer config --no-plugins --unset allow-plugins.phpstan/extension-installer;"
assert_eq "  the snapshot is gone" "$([[ -f "$F" ]] && echo kept || echo gone)" "gone"
t_run "$T_SH" "$RT" --dir "$R" --json
assert_eq "no snapshot: nothing removed, the toolchain packages listed" "$T_RC|$(jq -c '[.status, .unknown]' "$T_OUT")" '0|["no-snapshot",["drupal/coder","drupal/core-dev","phpstan/phpstan","rector/rector"]]'
printf '{"drupilot_testbed": {"created_by": "ddev-up.sh"}}\n' > "$R/.drupilot.json"
assert_exit "a test-bed drupilot built: refused" 2 "$T_SH" "$RT" --dir "$R" --dry-run
rm -f "$R/.drupilot.json"
printf '{"require-dev": {"drupal/core-dev": "12.0.0"}, "config": {"allow-plugins": true}}\n' > "$R/composer.json"
toolchain_origin_snapshot "$R"
printf '{"require-dev": {"drupal/core-dev": "12.0.0", "drupal/coder": "9.0.1"}, "config": {"allow-plugins": true}}\n' > "$R/composer.json"
t_run "$T_SH" "$RT" --dir "$R" --dry-run --json
assert_eq "a site that allows every plugin: no plugin to unset" "$(jq -c '[.remove, .unset_plugins]' "$T_OUT")" '[["drupal/coder"],[]]'
# Composer exits 1 when a removed package stays installed for a package the
# site requires (the 1.3 site test: drupal/core-dev needs coder and PHPStan),
# though require-dev no longer lists it: removed, with the package still installed.
cat > "$T_TMP/bin/ddev" <<S
#!/bin/sh
printf '%s\n' "\$*" >> "$T_TMP/calls"
case "\$1 \$2" in
  "describe "*|describe) printf '{"raw": {"status": "running"}}\n';;
  "composer remove") jq 'del(."require-dev"["drupal/coder"])' composer.json > c.tmp && mv c.tmp composer.json
     echo "Removal failed, drupal/coder is still present" >&2; exit 1;;
esac
exit 0
S
printf '{"packages-dev": [{"name": "drupal/coder"}, {"name": "drupal/core-dev"}]}\n' > "$R/composer.lock"
: > "$T_TMP/calls"
t_run "$T_SH" "$RT" --dir "$R" --yes --json
assert_eq "Composer fails but require-dev no longer lists it: removed, still installed as a dependency" \
  "$T_RC|$(jq -c '[.status, .still_installed]' "$T_OUT")|$(grep -c 'composer remove' "$T_TMP/calls")" '0|["removed",["drupal/coder"]]|1'
# composer remove drops the allow-plugins entry of every package it is given,
# also of one that stays installed (the site test "El Fogon": every later
# Composer call of the site stopped on phpstan/extension-installer): the
# site's own answer comes back, true or false, and so does the yes of a plugin
# drupilot allowed that stays installed; the one that is gone stays unset.
P="$T_TMP/site3"; mkdir -p "$P/.ddev" "$P/web/core/lib"; printf 'name: dpl-y\n' > "$P/.ddev/config.yaml"; printf '<?php\n' > "$P/web/core/lib/Drupal.php"
printf '{"require-dev": {"drupal/core-dev": "12.0.0"}, "config": {"allow-plugins": {"composer/installers": true, "phpstan/extension-installer": true, "drupal/coder": false}}}\n' > "$P/composer.json"
toolchain_origin_snapshot "$P"
printf '{"require-dev": {"drupal/core-dev": "12.0.0", "drupal/coder": "9", "phpstan/extension-installer": "1", "mglaman/composer-drupal-lenient": "1"},
  "config": {"allow-plugins": {"composer/installers": true, "phpstan/extension-installer": true, "drupal/coder": false, "dealerdirect/phpcodesniffer-composer-installer": true, "mglaman/composer-drupal-lenient": true}}}\n' > "$P/composer.json"
printf '{"packages-dev": [{"name": "drupal/coder"}, {"name": "phpstan/extension-installer"}, {"name": "drupal/core-dev"}]}\n' > "$P/composer.lock"
cat > "$T_TMP/bin/ddev" <<'S'
#!/bin/sh
ed() { jq "$@" composer.json > c.tmp && mv c.tmp composer.json; }
case "$1 $2" in
  "describe "*|describe) printf '{"raw": {"status": "running"}}\n';;
  "composer remove") for p; do case "$p" in */*) ed --arg p "$p" 'del(."require-dev"[$p], .config["allow-plugins"][$p])';; esac; done;;
  "composer config") if [ "$4" = --unset ]; then ed --arg p "${5#allow-plugins.}" 'del(.config["allow-plugins"][$p])'
    else ed --arg p "${4#allow-plugins.}" --argjson v "$5" '.config["allow-plugins"][$p] = $v'; fi;;
esac
exit 0
S
t_run "$T_SH" "$RT" --dir "$P" --yes --json
assert_eq "allow-plugins as the site had it, for what stays installed" \
  "$T_RC|$(jq -c '.restored_plugins | sort' "$T_OUT")|$(jq -S -c '.config["allow-plugins"]' "$P/composer.json")" \
  '0|["drupal/coder","phpstan/extension-installer"]|{"composer/installers":true,"drupal/coder":false,"phpstan/extension-installer":true}'
# --configs: a root config drupilot rendered goes while it is the render the
# lock recorded and git does not track it; an edited or a committed one stays.
C2="$T_TMP/site2"; mkdir -p "$C2/web/core/lib" "$C2/.phpstan-cache/x"; printf '<?php\n' > "$C2/web/core/lib/Drupal.php"
printf '{"require-dev": {}}\n' > "$C2/composer.json"
git -C "$C2" init -q
for f in rector.php rector-compat.php phpstan.neon phpcs.xml.dist; do
  printf 'render of %s\n' "$f" > "$C2/$f"
  DRUPILOT_PROJECT_DIR="$C2" lock_set_json ".templates[\"$f\"]" "{\"sha256\": \"sha256:$(sha256_hex < "$C2/$f")\"}" > /dev/null
done
printf 'edited\n' >> "$C2/phpstan.neon"
git -C "$C2" add phpcs.xml.dist
t_run "$T_SH" "$RT" --dir "$C2" --configs --dry-run --json
assert_eq "--configs: the untouched untracked renders and .phpstan-cache/ go, an edited or a tracked one stays" \
  "$T_RC|$(jq -c '[.status, .configs, [.configs_kept[].file]]' "$T_OUT")" '0|["dry-run",["rector.php","rector-compat.php",".phpstan-cache/"],["phpstan.neon","phpcs.xml.dist"]]'
t_run "$T_SH" "$RT" --dir "$C2" --configs --yes --json
assert_eq "  with --yes they are deleted, with no Composer call" \
  "$(jq -r .status "$T_OUT")|$(find "$C2" -mindepth 1 -maxdepth 1 ! -name .git ! -name web -exec basename {} \; | LC_ALL=C sort | tr '\n' ' ')" "removed|composer.json phpcs.xml.dist phpstan.neon "
t_run "$T_SH" "$RT" --dir "$C2" --json
assert_eq "without --configs no config is looked at" "$(jq -c '[.status, .configs]' "$T_OUT")" '["nothing",[]]'
# .ddev/config.testing.yaml is a render too, and a constraint of the site that
# drupilot pinned comes back when it admits the pinned version (the site test
# "La Marea": ~12.0.1 had become 12.0.1).
C3="$T_TMP/site4"; mkdir -p "$C3/.ddev" "$C3/web/core/lib"; printf '<?php\n' > "$C3/web/core/lib/Drupal.php"; printf 'name: dpl-z\n' > "$C3/.ddev/config.yaml"
printf '{"require-dev": {"drupal/core-dev": "~12.0.1", "phpstan/phpstan": "^2.4", "drupal/coder": "~8.3.1", "rector/rector": "dev-main"}}\n' > "$C3/composer.json"
toolchain_origin_snapshot "$C3"
printf '{"require-dev": {"drupal/core-dev": "12.0.1", "phpstan/phpstan": "2.5.0", "drupal/coder": "9.0.1", "rector/rector": "2.9.4"}}\n' > "$C3/composer.json"
printf 'web_environment: []\n' > "$C3/.ddev/config.testing.yaml"
DRUPILOT_PROJECT_DIR="$C3" lock_set_json '.templates[".ddev/config.testing.yaml"]' "{\"sha256\": \"sha256:$(sha256_hex < "$C3/.ddev/config.testing.yaml")\"}" > /dev/null
t_run "$T_SH" "$RT" --dir "$C3" --configs --dry-run --json
assert_eq "--configs: the testing environment; the constraints to put back: ~12.0.1 and ^2.4, not one that does not admit the pin nor a branch" \
  "$(jq -c '[.configs, .restored_constraints]' "$T_OUT")" '[[".ddev/config.testing.yaml"],[{"name":"drupal/core-dev","constraint":"~12.0.1"},{"name":"phpstan/phpstan","constraint":"^2.4"}]]'
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\ncase "$1" in describe) printf "{\\"raw\\": {\\"status\\": \\"running\\"}}\\n";; esac\nexit 0\n' "$T_TMP/calls4" > "$T_TMP/bin/ddev"
t_run "$T_SH" "$RT" --dir "$C3" --configs --yes --json
assert_eq "  with --yes: composer writes the constraints and keeps the lock's versions" \
  "$(jq -r .status "$T_OUT")|$(grep '^composer' "$T_TMP/calls4" | tr '\n' ';')|$(find "$C3" -name '*.bak' -o -name config.testing.yaml | wc -l | tr -d ' ')" \
  "removed|composer require --dev --no-update --no-interaction drupal/core-dev:~12.0.1 phpstan/phpstan:^2.4;composer update --lock --no-install --no-interaction;|0"
printf '#!/bin/sh\ncase "$1 $2" in describe*) printf "{\\"raw\\": {\\"status\\": \\"running\\"}}\\n";; "composer require") printf "{}" > composer.json;; "composer update") exit 2;; esac\nexit 0\n' > "$T_TMP/bin/ddev"
cp "$C3/composer.json" "$T_TMP/before.json"
printf '{"require-dev": {"drupal/core-dev": "~12.0.1"}}\n' > "$C3/composer.json"; toolchain_origin_snapshot "$C3"; cp "$T_TMP/before.json" "$C3/composer.json"
t_run "$T_SH" "$RT" --dir "$C3" --yes --json
assert_eq "  Composer refuses: composer.json is as it was" "$(jq -c .restored_constraints "$T_OUT")|$(cmp -s "$C3/composer.json" "$T_TMP/before.json" && echo same)" "[]|same"
assert_exit "an unknown flag: exit 1" 1 "$T_SH" "$RT" --bogus
assert_eq "install-toolchain.sh keeps the snapshot on your own site only" \
  "$(grep -c 'testbed_kind "\$ROOT")" != "none" ]] || toolchain_origin_snapshot' "$T_REPO/scripts/env/install-toolchain.sh")" "1"
t_done
