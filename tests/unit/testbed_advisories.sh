#!/usr/bin/env bash
# Security advisories (Composer 2.9 and later refuses a version that has one):
# testbed_allow_advisories (scripts/lib/toolchain.sh) turns that check off on a
# test-bed drupilot built, once and with a warning, and never on your own
# site, where install-toolchain.sh fails and says what to do. Found when every
# Drupal 11 and 12 core pinned or had a package with an advisory.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
mkdir -p "$T_TMP/bin"
cat > "$T_TMP/bin/ddev" <<S
#!/bin/sh
printf '%s\n' "\$*" >> "$T_TMP/calls"
case "\$1 \$2" in
  "describe "*) printf '{"raw":{"status":"running"}}\n';;
  "composer config") case "\$*" in *block-insecure*) jq '.config.audit["block-insecure"] = false' composer.json > c.tmp && mv c.tmp composer.json;; esac;;
  "composer require") echo "    - drupal/core-recommended 12.0.1 requires x/y ~2.12.0 -> found x/y[2.12.0] but these were not loaded, because they are affected by security advisories (\"PKSA-1\")."; exit 2;;
  "version "*|"--version "*) printf 'ddev version v1.25.4\n';;
esac
exit 0
S
printf '#!/bin/sh\nexit 0\n' > "$T_TMP/bin/docker"; chmod +x "$T_TMP/bin/"*; PATH="$T_TMP/bin:$PATH"
root() {  # root DIR [bed]
  mkdir -p "$1/web/core/lib" "$1/.ddev"; printf 'name: x\n' > "$1/.ddev/config.yaml"
  printf "<?php\nclass Drupal {\n  const VERSION = '12.0.1';\n}\n" > "$1/web/core/lib/Drupal.php"
  printf '{"require":{"drupal/core-recommended":"^12"},"config":{"allow-plugins":true}}\n' > "$1/composer.json"
  [[ "${2:-}" != "bed" ]] || printf '{"drupilot_testbed":{"created_by":"ddev-up.sh"}}\n' > "$1/.drupilot.json"
}
blk() { jq -c '.config.audit["block-insecure"]' "$1/composer.json"; }
root "$T_TMP/bed" bed; root "$T_TMP/site"; root "$T_TMP/new"
testbed_allow_advisories "$T_TMP/bed" 2> "$T_TMP/err"
assert_eq "a test-bed: the check is off, with a warning" "$(blk "$T_TMP/bed")|$(grep -c 'Test-bed only' "$T_TMP/err")" "false|1"
: > "$T_TMP/calls"; testbed_allow_advisories "$T_TMP/bed" 2> "$T_TMP/err"
assert_eq "  once: nothing the second time" "$(cat "$T_TMP/calls" "$T_TMP/err")" ""
testbed_allow_advisories "$T_TMP/site" 2> /dev/null
assert_eq "your own site: the check stays, Composer is not called" "$(blk "$T_TMP/site")|$(cat "$T_TMP/calls")" "null|"
testbed_allow_advisories "$T_TMP/new" new 2> /dev/null
assert_eq "a test-bed being built, before its marker" "$(blk "$T_TMP/new")" "false"

t_run env PATH="$PATH" "$T_SH" "$T_REPO/scripts/env/install-toolchain.sh" --dir "$T_TMP/site" --json
assert_eq "install-toolchain.sh on your own site: it fails, the check still on" "$T_RC|$(jq -r .status "$T_OUT")|$(blk "$T_TMP/site")" "1|composer-failed|null"
assert_match "  and says why and what to do" "$(t_err)" "on your own site drupilot leaves that check on.*require drupal/core instead"
printf 'Your requirements could not be resolved\n' > "$T_TMP/log"
assert_exit "another Composer failure is not one of advisories" 1 composer_advisory_block "$T_TMP/log"
t_done
