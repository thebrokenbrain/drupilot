#!/usr/bin/env bash
# negative-control.sh --mutation-patch on a subject inside a bigger repository
# (the site test "El Fogon"): git apply reads the paths of a "diff --git" patch
# from the repository's root and silently skips the files outside the current
# directory, so the control ran on unchanged code and called a good test
# "ineffective".
# Docker-free: a stub PHPUnit that is red while the guard is missing.
# - paths relative to the subject, and paths relative to the repository: the
#   control is effective and the file is back byte for byte;
# - a subject that is its own repository, and one in no repository: the same;
# - a patch that does not apply, and one that touches a test: refused.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
NC="$T_REPO/scripts/tests/negative-control.sh"
mkdir -p "$T_TMP/bin"
printf '#!/bin/sh\nexit 0\n' > "$T_TMP/bin/docker"
cat > "$T_TMP/bin/ddev" <<'SH'
#!/bin/sh
case "$1" in
  --version|version) echo "ddev version v1.25.4";;
  describe) echo '{"raw":{"status":"running"}}';;
  exec) shift; exec "$@";;
esac
exit 0
SH
chmod +x "$T_TMP/bin/docker" "$T_TMP/bin/ddev"; PATH="$T_TMP/bin:$PATH"; export PATH
G() { git -c user.name=t -c user.email=t@example.com "$@"; }
# mk ROOT -> a Drupal root with the module m, its Unit test and a stub PHPUnit.
mk() {
  local r="$1" m="$1/web/modules/custom/m"
  mkdir -p "$r/web/core/lib" "$r/vendor/bin" "$r/.ddev" "$m/src" "$m/tests/src/Unit"
  printf "<?php\nclass Drupal { const VERSION = '11.5.1'; }\n" > "$r/web/core/lib/Drupal.php"
  printf 'name: dpl-x\ntype: drupal11\ndocroot: web\n' > "$r/.ddev/config.yaml"; printf '<phpunit/>\n' > "$r/web/core/phpunit.xml.dist"
  printf '{"require": {"drupal/core": "^11"}}\n' > "$r/composer.json"
  printf 'name: M\ntype: module\ncore_version_requirement: ^11\n' > "$m/m.info.yml"
  printf '<?php\nnamespace Drupal\\m;\nclass A {\n  public $guard = TRUE;\n}\n' > "$m/src/A.php"
  printf '<?php\nnamespace Drupal\\Tests\\m\\Unit;\nclass ATest extends \\Drupal\\Tests\\UnitTestCase {\n  public function testA(): void {}\n}\n' > "$m/tests/src/Unit/ATest.php"
  cat > "$r/vendor/bin/phpunit" <<S
#!/bin/sh
log=""
while [ \$# -gt 0 ]; do case "\$1" in --log-junit) log="\$2"; shift;; --version) echo "PHPUnit 11.5.0"; exit 0;; esac; shift; done
if grep 'guard = TRUE' "$m/src/A.php" > /dev/null; then body='/>'; rc=0; else body='><failure type="x">no guard</failure></testcase>'; rc=1; fi
[ -z "\$log" ] || printf '<?xml version="1.0"?>\n<testsuites>\n<testsuite name="s">\n<testcase name="testA" class="Drupal\\\\Tests\\\\m\\\\Unit\\\\ATest" file="x"%s\n</testsuite>\n</testsuites>\n' "\$body" > "\$log"
exit \$rc
S
  chmod +x "$r/vendor/bin/phpunit"
}
# patch PREFIX FILE [git] -> a mutation patch dropping the guard; `git`: with
# the "diff --git" header, which makes git apply read the paths from the
# repository's root.
patch() {
  : > "$2"; [ -z "${3:-}" ] || printf 'diff --git a/%s b/%s\n' "$1src/A.php" "$1src/A.php" > "$2"
  printf -- '--- a/%s\n+++ b/%s\n@@ -1,5 +1,5 @@\n <?php\n namespace Drupal\\m;\n class A {\n-  public $guard = TRUE;\n+  public $guard = FALSE;\n }\n' "$1src/A.php" "$1src/A.php" >> "$2"
}
run() { t_run "$T_SH" "$NC" --subject "$1/web/modules/custom/m" --filter ATest --type unit --mutation-patch "$2" --json; }
patch "" "$T_TMP/sub.patch"; patch "web/modules/custom/m/" "$T_TMP/root.patch"
patch "" "$T_TMP/sub-git.patch" git; patch "web/modules/custom/m/" "$T_TMP/root-git.patch" git

mk "$T_TMP/site"; ( cd "$T_TMP/site" && G init -q && G add -A && G commit -qm base )
A="$T_TMP/site/web/modules/custom/m/src/A.php"; H="$(git hash-object "$A")"
for k in sub sub-git root root-git; do
  run "$T_TMP/site" "$T_TMP/$k.patch"
  assert_eq "a module in the site's repository, the $k patch: effective, restored" \
    "$T_RC|$(jq -c '[.verdict, .restored_identical, .mutation.paths]' "$T_OUT")|$(git hash-object "$A")" "0|[\"effective\",true,[\"src/A.php\"]]|$H"
done
mk "$T_TMP/own"; ( cd "$T_TMP/own/web/modules/custom/m" && G init -q && G add -A && G commit -qm base )
run "$T_TMP/own" "$T_TMP/sub-git.patch"
assert_eq "a module that is its own repository" "$T_RC|$(jq -r .verdict "$T_OUT")" "0|effective"
mk "$T_TMP/none"; run "$T_TMP/none" "$T_TMP/sub.patch"
assert_eq "a module in no repository" "$T_RC|$(jq -r .verdict "$T_OUT")" "0|effective"
patch "nope/" "$T_TMP/bad.patch"; run "$T_TMP/site" "$T_TMP/bad.patch"
assert_eq "a patch of a file that is not there: refused, not a verdict" "$T_RC|$(wc -c < "$T_OUT" | tr -d ' ')" "1|0"
printf -- '--- a/tests/src/Unit/ATest.php\n+++ b/tests/src/Unit/ATest.php\n@@ -1,1 +1,1 @@\n-<?php\n+<?php \n' > "$T_TMP/t.patch"
run "$T_TMP/site" "$T_TMP/t.patch"
assert_eq "a patch of a test: refused" "$T_RC|$(git hash-object "$A")" "1|$H"
t_done
