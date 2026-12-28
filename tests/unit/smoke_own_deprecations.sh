#!/usr/bin/env bash
# phpunit_log_own_deprecations (scripts/lib/toolchain.sh): install-smoke.sh
# tells the subject's own runtime deprecations from core's, contrib's and
# other extensions' (the 1.3 site test: 29 for a theme), never counting the
# smoke test's own path, and a longer machine name holding it is not it.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
L="$T_TMP/phpunit.log"
cat > "$L" <<'LOG'
There were 4 deprecations:

1) /var/www/html/vendor/symfony/deprecation-contracts/function.php:25
Since symfony/dependency-injection 8.1: tagged locators are deprecated.

* Drupal\Tests\drupilot_smoke\Functional\DrupilotInstallSmokeTest::testInstallSmoke (11 times)
  /var/www/html/.drupilot/smoke/acme_base/DrupilotInstallSmokeTest.php:48

2) /var/www/html/web/core/lib/Drupal/Core/Hook/HookCollectorPass.php:159
Code in acme_base.theme is deprecated in drupal:11.5.0. Use classes instead.

3) /var/www/html/web/core/lib/Drupal/Core/Hook/HookCollectorPass.php:159
Code in acme_base_extra.module is deprecated in drupal:11.5.0.

4) /var/www/html/web/themes/custom/acme_base/acme_base.theme:12
A deprecated call.

OK, but there were issues!
Tests: 1, Assertions: 9, Deprecations: 4.
LOG
assert_eq "the subject's own: its name as a word or its path, not the smoke test's lines nor a longer name" \
  "$(phpunit_log_own_deprecations "$L" acme_base)" "2"
assert_eq "another extension's" "$(phpunit_log_own_deprecations "$L" acme_base_extra)" "1"
assert_eq "a missing log: 0" "$(phpunit_log_own_deprecations "$T_TMP/none" acme_base)" "0"
assert_eq "install-smoke.sh reports it" "$(grep -c 'phpunit_log_own_deprecations "\$LOG" "\$MN"' "$T_REPO/scripts/tests/install-smoke.sh")" "1"
t_done
