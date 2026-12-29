#!/usr/bin/env bash
# run-phpunit.sh on Drupal 10 (the site test "El Fogon"): PHPUnit 9 exits 1
# when every test passed and Symfony's deprecation helper lists notices, and
# the pre-port baseline called those green groups failed. Stub PHPUnit:
# - every test passes, notices listed: passed, exit 0;
# - a failing test with notices, a risky run, an exit 1 with no notice, and
#   the same output on Drupal 11: still a failure.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
R="$T_TMP/site"; M="$R/web/modules/custom/m"; B="$T_TMP/bin"
mkdir -p "$R/web/core/lib" "$R/vendor/bin" "$R/.ddev" "$M/tests/src/Unit" "$B"
printf '{"name":"x/site"}\n' > "$R/composer.json"; printf '<phpunit/>\n' > "$R/web/core/phpunit.xml.dist"
printf 'name: dpl-x\ntype: drupal10\ndocroot: web\n' > "$R/.ddev/config.yaml"
printf 'name: M\ntype: module\ncore_version_requirement: ^10 || ^11\n' > "$M/m.info.yml"
printf '<?php\nclass ATest {}\n' > "$M/tests/src/Unit/ATest.php"
printf '#!/bin/sh\nexit 0\n' > "$B/docker"
cat > "$B/ddev" <<'SH'
#!/bin/sh
case "$1" in --version|version) echo "ddev version v1.25.4";; describe) echo '{"raw":{"status":"running"}}';; exec) shift; exec "$@";; esac
exit 0
SH
cat > "$R/vendor/bin/phpunit" <<'SH'
#!/bin/sh
[ "$1" = --version ] && { echo "PHPUnit 9.6.20"; exit 0; }
log=""; prev=""; for a; do [ "$prev" = "--log-junit" ] && log="$a"; prev="$a"; done
b=""; [ -z "$STUB_FAIL" ] || b="<failure type=\"x\">no</failure>"
printf '<testsuites>\n<testsuite name="s">\n<testcase name="testA" class="Drupal\\Tests\\m\\Unit\\ATest" file="x">%s\n</testcase>\n</testsuite>\n</testsuites>\n' "$b" > "$log"
if [ -n "$STUB_FAIL" ]; then echo "FAILURES!"; echo "Tests: 1, Assertions: 1, Failures: 1."
elif [ -n "$STUB_RISKY" ]; then echo "OK, but incomplete, skipped, or risky tests!"; echo "Tests: 1, Assertions: 0, Risky: 1."
else echo "OK (1 test, 3 assertions)"; fi
[ -n "$STUB_QUIET" ] || printf '\nRemaining self deprecation notices (3)\n\n  3x: old\n'
exit 1
SH
chmod +x "$B/docker" "$B/ddev" "$R/vendor/bin/phpunit"; PATH="$B:$PATH"; export PATH STUB_FAIL="" STUB_RISKY="" STUB_QUIET=""
core() { printf "<?php\nclass Drupal {\n  const VERSION = '%s';\n}\n" "$1" > "$R/web/core/lib/Drupal.php"; }
run() { t_run env "$@" "$T_SH" "$T_REPO/scripts/tests/run-phpunit.sh" --subject "$M" --type unit --no-record --no-baseline --result-file "$T_TMP/res.json"; }
v() { printf '%s|%s' "$T_RC" "$(jq -c '[.group_results[] | .status]' "$T_TMP/res.json")"; }
core 10.6.24
run A=1; assert_eq "every test passed, notices only: passed" "$(v)" '0|["passed"]'
assert_match "  said" "$(t_err)" 'only for the deprecation notices above'
assert_match "  PHPUnit's output is shown" "$(cat "$T_OUT" "$T_ERR")" 'Remaining self deprecation notices \(3\)'
run STUB_FAIL=1; assert_eq "a failing test: failed" "$(v)" '3|["failed"]'
run STUB_RISKY=1; assert_eq "a risky test: failed" "$(v)" '3|["failed"]'
run STUB_QUIET=1; assert_eq "an exit 1 with no notice: failed" "$(v)" '3|["failed"]'
core 11.5.1
run A=1; assert_eq "on Drupal 11 the exit code stands" "$(v)" '3|["failed"]'
t_done
