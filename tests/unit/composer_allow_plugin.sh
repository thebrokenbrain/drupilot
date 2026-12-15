#!/usr/bin/env bash
# composer_allow_plugin (scripts/lib/toolchain.sh): a project that allows every
# Composer plugin ("allow-plugins": true) is left as it is, since one more key
# would turn it into a list of one; any other project gets the plugin allowed;
# install-toolchain.sh allows its plugins only through it.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
R="$T_TMP/site"; mkdir -p "$R" "$T_TMP/bin"
cat > "$T_TMP/bin/ddev" <<S
#!/bin/sh
printf '%s\n' "\$*" >> "$T_TMP/calls"
S
chmod +x "$T_TMP/bin/ddev"
PATH="$T_TMP/bin:$PATH"
printf '{"config": {"allow-plugins": true}}\n' > "$R/composer.json"
assert_exit "every plugin allowed: nothing to do" 0 composer_allow_plugin "$R" phpstan/extension-installer
assert_eq "  and Composer is not called" "$(cat "$T_TMP/calls" 2> /dev/null)" ""
printf '{"config": {"allow-plugins": {"composer/installers": true}}}\n' > "$R/composer.json"
assert_exit "a list: the plugin is added" 0 composer_allow_plugin "$R" phpstan/extension-installer
assert_eq "  with composer config" "$(cat "$T_TMP/calls")" "composer config --no-plugins allow-plugins.phpstan/extension-installer true"
: > "$T_TMP/calls"; printf '{}\n' > "$R/composer.json"
composer_allow_plugin "$R" a/b
assert_eq "no allow-plugins at all: added too" "$(cat "$T_TMP/calls")" "composer config --no-plugins allow-plugins.a/b true"
assert_exit "no root or plugin: refused" 1 composer_allow_plugin "" a/b
assert_eq "install-toolchain.sh allows plugins only through it" \
  "$(grep -c 'composer config --no-plugins.*allow-plugins' "$T_REPO/scripts/env/install-toolchain.sh")|$(grep -c 'composer_allow_plugin "\$ROOT"' "$T_REPO/scripts/env/install-toolchain.sh")" "1|2"
t_done
