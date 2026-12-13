#!/usr/bin/env bash
# Submodule tests (training run module 13, log_entity: its only test sat in
# modules/log_entity_login_attempts/tests/src/Functional and drupilot neither
# listed nor ran it, so the subject was "not-verified-no-tests"):
# - subject_test_dirs lists the subject's tests/src/<group> first, then each
#   nested extension's (a *.info.yml next to its tests/), never one without an
#   info.yml, under vendor/ or under a dot directory;
# - discover-tests.sh counts the submodule's classes;
# - run-phpunit.sh (stub docker/ddev/PHPUnit, Docker-free) runs one PHPUnit per
#   directory, records every test, and a failing submodule run fails its group;
# - a directory that crashes (no test result) while its group ran elsewhere is
#   listed in crashed_dirs: a regression against a baseline that ran it, and a
#   failure of its tests after a baseline where it crashed is not-baselined.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"

R="$T_TMP/site"; S="$R/web/modules/custom/m"
mkdir -p "$R/web/core/lib" "$R/vendor/bin" "$R/.ddev" "$S/tests/src/Unit" \
  "$S/modules/sub/tests/src/Functional" "$S/modules/sub/tests/src/Unit" "$S/modules/noinfo/tests/src/Unit" \
  "$S/vendor/x/y/tests/src/Unit" "$S/.cache/z/tests/src/Unit"
printf '{"name":"x/site"}\n' > "$R/composer.json"
printf 'name: dpl-x\ntype: drupal11\ndocroot: web\n' > "$R/.ddev/config.yaml"
printf "<?php\nclass Drupal {\n  const VERSION = '11.4.8';\n}\n" > "$R/web/core/lib/Drupal.php"
printf '<phpunit/>\n' > "$R/web/core/phpunit.xml.dist"
printf 'name: M\ntype: module\ncore_version_requirement: ^10 || ^11\n' > "$S/m.info.yml"
printf 'name: Sub\ntype: module\ncore_version_requirement: ^10 || ^11\n' > "$S/modules/sub/sub.info.yml"
for d in tests/src/Unit modules/sub/tests/src/Functional modules/sub/tests/src/Unit modules/noinfo/tests/src/Unit vendor/x/y/tests/src/Unit .cache/z/tests/src/Unit; do
  c="$(printf '%s' "$d" | tr -c 'A-Za-z0-9\n' '_')"
  printf '<?php\nclass %sTest {}\n' "$c" > "$S/$d/${c}Test.php"
done

assert_eq "subject_test_dirs Unit: the subject's, then the submodule's" \
  "$(subject_test_dirs "$S" Unit | tr '\n' ',')" "tests/src/Unit,modules/sub/tests/src/Unit,"
assert_eq "  Functional: the submodule's only" "$(subject_test_dirs "$S" Functional | tr '\n' ',')" "modules/sub/tests/src/Functional,"
assert_eq "  Kernel: none" "$(subject_test_dirs "$S" Kernel)" ""

t_run "$T_SH" "$T_REPO/scripts/tests/discover-tests.sh" --subject "$S" --json
assert_eq "discover-tests: the submodule's classes counted" \
  "$T_RC|$(jq -c '[.unit, .functional, .total, [.files[].path]]' "$T_OUT")" \
  '0|[2,1,3,["tests/src/Unit/tests_src_UnitTest.php","modules/sub/tests/src/Unit/modules_sub_tests_src_UnitTest.php","modules/sub/tests/src/Functional/modules_sub_tests_src_FunctionalTest.php"]]'

B="$T_TMP/bin"; mkdir -p "$B"
printf '#!/bin/sh\ncase "$1" in --version|version) echo "Docker version 29.0.0, build x";; esac\nexit 0\n' > "$B/docker"
cat > "$B/ddev" <<'SH'
#!/bin/sh
case "$1" in
  --version|version) echo "ddev version v1.25.4";;
  describe) echo '{"raw":{"status":"running"}}';;
  exec) shift; [ "$1" = sh ] && exec "$@"; exec "$@";;
esac
exit 0
SH
# The stub PHPUnit: one testcase per PATH, in the namespace of the extension
# that holds it (Drupal\Tests\<ext>\<Group>); it fails when PATH is
# STUB_FAIL, adds a failing NewTest when PATH is STUB_NEW, dies without a
# result (255) when PATH is STUB_CRASH, and cannot run (127) for STUB_127.
cat > "$R/vendor/bin/phpunit" <<'SH'
#!/bin/sh
[ "$1" = --version ] && { echo "PHPUnit 11.5.50"; exit 0; }
log=""; prev=""; for a; do [ "$prev" = "--log-junit" ] && log="$a"; prev="$a"; done
for p; do :; done
echo "$p" >> "$STUB_LOG"
[ "$p" = "$STUB_CRASH" ] && { echo "PHP Fatal error" >&2; exit 255; }
[ "$p" = "$STUB_127" ] && exit 127
g="${p##*/}"; e="${p%/tests/src/*}"; e="${e##*/}"
c="Drupal\\Tests\\$e\\$g\\${g}Test"
f=""; [ "$p" = "$STUB_FAIL" ] && f='<failure>x</failure>'
x=""; [ "$p" = "$STUB_NEW" ] && x="<testcase name=\"testNew\" class=\"Drupal\\Tests\\$e\\$g\\NewTest\">
<failure>new</failure>
</testcase>"
# PHPUnit 9 writes its log after core's bootstrap changed to the docroot: a
# relative path would land there.
cd web
printf '<testsuites><testsuite>\n<testcase name="testIt" class="%s">\n%s\n</testcase>\n%s\n</testsuite></testsuites>\n' "$c" "$f" "$x" > "$log"
[ -n "$f$x" ] && exit 1
exit 0
SH
chmod +x "$B/docker" "$B/ddev" "$R/vendor/bin/phpunit"
LT="$(project_state_path "$S")/last-test.json"
export STUB_LOG="$T_TMP/calls"
rp() { : > "$STUB_LOG"; t_run env PATH="$B:$PATH" CLAUDE_PLUGIN_ROOT="$T_REPO" STUB_FAIL="${FAIL:-}" STUB_CRASH="${CRASH:-}" STUB_NEW="${NEW:-}" STUB_127="${E127:-}" "$T_SH" "$T_REPO/scripts/tests/run-phpunit.sh" --subject "$S" --type all; }
rp
assert_eq "run-phpunit: one run per directory, the subject's first" "$T_RC|$(tr '\n' ',' < "$STUB_LOG")" \
  "0|web/modules/custom/m/tests/src/Unit,web/modules/custom/m/modules/sub/tests/src/Unit,web/modules/custom/m/modules/sub/tests/src/Functional,"
assert_eq "  verified, the three tests recorded, two groups passed" \
  "$(jq -c '[.preservation, (.tests | length), .subject_has_tests, [.group_results[] | [.group, .status, .executed]]]' "$LT")" \
  '["verified",3,true,[["Unit","passed",2],["Functional","passed",1]]]'
FAIL=web/modules/custom/m/modules/sub/tests/src/Unit rp
assert_eq "a failing submodule run fails its group (exit 3)" "$T_RC|$(jq -c '[.group_results[] | [.group, .status]]' "$LT")" '3|[["Unit","failed"],["Functional","passed"]]'
SU=web/modules/custom/m/modules/sub/tests/src/Unit
rp() { : > "$STUB_LOG"; t_run env PATH="$B:$PATH" CLAUDE_PLUGIN_ROOT="$T_REPO" STUB_FAIL="${FAIL:-}" STUB_CRASH="${CRASH:-}" STUB_NEW="${NEW:-}" STUB_127="${E127:-}" "$T_SH" "$T_REPO/scripts/tests/run-phpunit.sh" --subject "$S" --type all "$@"; }
rp --baseline
CRASH="$SU" rp
assert_eq "a submodule directory crashed after a green baseline: crashed_dirs, a dir-crashed regression (exit 3)" \
  "$T_RC|$(jq -c '[.preservation, ([.group_results[] | select(.group == "Unit")][0] | [.status, .crashed_dirs]), [.baseline.regressions[] | [.basis, .dir]]]' "$LT")" \
  '3|["regression",["failed",["modules/sub/tests/src/Unit"]],[["dir-crashed","modules/sub/tests/src/Unit"]]]'
CRASH="$SU" rp --baseline
FAIL="$SU" rp
assert_eq "  its test failing after a baseline where it crashed: not-baselined, never a regression" \
  "$T_RC|$(jq -c '[.preservation, [.baseline.regressions[].id], [.baseline.not_baselined[].basis]]' "$LT")" \
  '3|["not-verified-unbaselined",[],["baseline-group-crashed"]]'
MU=web/modules/custom/m/tests/src/Unit
NEW="$MU" rp
assert_eq "  a new failing test of the subject's own directory (the baseline crashed only the submodule's): a regression" \
  "$T_RC|$(jq -c '[.preservation, [.baseline.regressions[] | [.id, .basis]]]' "$LT")" \
  '3|["regression",[["Drupal\\Tests\\m\\Unit\\NewTest::testNew","not-in-baseline"]]]'
CRASH="$SU" rp --baseline
CRASH="$SU" E127="$MU" rp
assert_eq "a directory PHPUnit cannot run (127) is blocked (verified-partial: Functional ran), never a crashed directory or a regression" \
  "$T_RC|$(jq -c '[.preservation, ([.group_results[] | select(.group == "Unit")][0] | [.status, (.crashed_dirs // [])]), [.baseline.regressions[] | .basis]]' "$LT")" \
  '2|["verified-partial",["blocked",[]],[]]'
rp --baseline
FAIL="$MU" CRASH="$SU" rp
assert_eq "the subject's test still fails while the submodule's directory crashes: its own dir-crashed regression next to the test" \
  "$T_RC|$(jq -c '[.preservation, [.baseline.regressions[] | (.id // .dir)]]' "$LT")" \
  '3|["regression",["Drupal\\Tests\\m\\Unit\\UnitTest::testIt","modules/sub/tests/src/Unit"]]'
CRASH="$SU" rp --baseline
cp "$R/vendor/bin/phpunit" "$T_TMP/phpunit.keep"
cat > "$R/vendor/bin/phpunit" <<SH
#!/bin/sh
for p; do :; done
case "\$p" in */Unit) [ "\$1" = --version ] || { echo "\$p" >> "\$STUB_LOG"; exit 255; };; esac
exec "$T_TMP/phpunit.keep" "\$@"
SH
rp
assert_eq "the whole group crashes after a baseline that crashed only the submodule: the subject's directory is a regression, the submodule's not baselined" \
  "$T_RC|$(jq -c '[.preservation, [.baseline.regressions[] | .dir], [.baseline.not_baselined[] | .dir]]' "$LT")" \
  '3|["regression",["tests/src/Unit"],["modules/sub/tests/src/Unit"]]'
cp "$T_TMP/phpunit.keep" "$R/vendor/bin/phpunit"
# A site's core update (the 1.1 site test: the baseline taken after it called
# what the update broke "already failing").
BLF="$(dirname "$LT")/test-baseline.json"
rp --baseline
assert_eq "the baseline records the core it ran on" "$(jq -r .core_version "$BLF")" "11.4.8"
printf "<?php\nclass Drupal {\n  const VERSION = '11.5.0';\n}\n" > "$R/web/core/lib/Drupal.php"
FAIL="$MU" rp --baseline
assert_eq "the same code on a newer core: the baseline of the older one is kept" "$T_RC|$(jq -r '[.core_version, .failed] | join(" ")' "$BLF")" "0|11.4.8 0"
FAIL="$MU" rp
assert_eq "  what the update broke is a regression" "$T_RC|$(jq -r .preservation "$LT")" "3|regression"
printf '<?php\n// edited\n' > "$S/edited.php"
FAIL="$MU" rp --baseline
assert_eq "  a changed module takes a new one" "$(jq -r .core_version "$BLF")" "11.5.0"
# A site that never went through the setup: without SIMPLETEST_DB no test
# starts. That is the environment, never a baseline of failures.
cat > "$R/vendor/bin/phpunit" <<'SH'
#!/bin/sh
[ "$1" = --version ] && { echo "PHPUnit 11.5.50"; exit 0; }
log=""; prev=""; for a; do [ "$prev" = "--log-junit" ] && log="$a"; prev="$a"; done
echo "db=$SIMPLETEST_DB url=$SIMPLETEST_BASE_URL" >> "$STUB_LOG"
m=""; [ -n "$SIMPLETEST_DB" ] || m='<error type="Exception">Drupal\Tests\m\Unit\T::testIt
Exception: There is no database connection so no tests can be run. You must provide a SIMPLETEST_DB environment variable to run PHPUnit based functional tests</error>'
printf '<testsuites><testsuite>\n<testcase name="testIt" class="Drupal\\Tests\\m\\Unit\\T">\n%s\n</testcase>\n</testsuite></testsuites>\n' "$m" > "$log"
[ -z "$m" ]
SH
chmod +x "$R/vendor/bin/phpunit"; rm -f "$BLF"; printf '<?php\n// again\n' > "$S/edited.php"
unset SIMPLETEST_DB SIMPLETEST_BASE_URL DDEV_DATABASE_FAMILY
rp --baseline
assert_eq "no SIMPLETEST_DB and no DDEV database: exit 2, no baseline" "$T_RC|$([[ -e "$BLF" ]] && echo written || echo none)" "2|none"
rp
assert_eq "  a run is blocked, with the reason, never a regression" \
  "$T_RC|$(jq -c '[.preservation, .executed, (.blocked_reason | test("SIMPLETEST_DB"))]' "$LT")" '2|["not-verified-blocked",0,true]'
export DDEV_DATABASE_FAMILY=mysql
rp --baseline
assert_eq "with DDEV's database: the variables are given and the baseline taken" \
  "$T_RC|$(sed -n '1p' "$STUB_LOG")|$(jq -r .status "$BLF")" "0|db=mysql://db:db@db/db url=http://localhost|passed"
assert_eq "ddev_test_env js: Selenium's address" "$(PATH="$B:$PATH" ddev_test_env "$R" js | sed -n '2p')" "SIMPLETEST_BASE_URL=http://web"
assert_eq "  the add-ons' variables: only the other groups' address changes" \
  "$(PATH="$B:$PATH" SIMPLETEST_DB=x SIMPLETEST_BASE_URL=http://web ddev_test_env "$R" web)|$(PATH="$B:$PATH" SIMPLETEST_DB=x SIMPLETEST_BASE_URL=http://web ddev_test_env "$R" js)" "SIMPLETEST_BASE_URL=http://localhost|"
printf '<phpunit><php><env name="SIMPLETEST_DB" value="sqlite://x"/></php></phpunit>\n' > "$R/web/core/phpunit.xml"
assert_eq "  a phpunit.xml with its own database wins" "$(PATH="$B:$PATH" ddev_test_env "$R" web)" ""
t_done
