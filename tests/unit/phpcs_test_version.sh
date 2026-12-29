#!/usr/bin/env bash
# run-phpcs.sh passes PHPCompatibility the PHP window of the module's frozen
# plan (php.phpcompat_testversion, as run-phpcompat.sh), or "<target>-"
# without a plan; DRUPILOT_PHPCS_TEST_VERSION still wins. And --fix keeps
# phpcbf off the comment sniffs. Stub phpcs and phpcbf.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
R="$T_TMP/root"; S="$R/web/modules/custom/legacy_widgets"; B="$T_TMP/bin"
mkdir -p "$R/web/core/lib" "$R/web/modules/custom" "$R/vendor/bin" "$B"
printf '{"name":"x/root"}\n' > "$R/composer.json"
printf "<?php\nclass Drupal {\n  const VERSION = '12.0.1';\n}\n" > "$R/web/core/lib/Drupal.php"
cp -R "$T_REPO/tests/fixtures/legacy_widgets" "$S"
rm -f "$S"/phpcs.xml* "$S"/.phpcs.xml*  # its ruleset sets a testVersion of its own, which always wins
printf '#!/bin/sh\ncase "$1" in -r) echo 8.5.9;; -v) echo "PHP 8.5.9 (cli)";; esac\nexit 0\n' > "$B/php"
printf '#!/bin/sh\necho "Composer version 2.8.0"\n' > "$B/composer"
printf '#!/bin/sh\ncase " $* " in *" -i "*) echo "The installed coding standards are Drupal and DrupalPractice"; exit 0;; esac\necho "$*" >> "%s/calls"\necho %s\n' "$T_TMP" "'{\"totals\":{\"errors\":0,\"warnings\":0,\"fixable\":0},\"files\":{}}'" > "$R/vendor/bin/phpcs"
chmod +x "$B/"* "$R/vendor/bin/phpcs"
export DRUPILOT_TARGET_MAJOR=12
tv() { : > "$T_TMP/calls"; t_run env PATH="$B:$PATH" "$@" "$T_SH" "$T_REPO/scripts/analysis/run-phpcs.sh" --subject "$S" --json; printf '%s|%s' "$(grep -o 'testVersion [^ ]*' "$T_TMP/calls" | sort -u)" "$(jq -r .test_version_source "$(project_state_path "$S")/phpcs-ruleset.json")"; }
assert_eq "no plan: the target and above" "$(tv)" "testVersion 8.5-|php-target"
t_run "$T_SH" "$T_REPO/scripts/analysis/upgrade-path.sh" --subject "$S" --phase draft --freeze --json
W="$(plan_get_own "$S" .php.phpcompat_testversion)"
assert_match "the frozen plan has a window" "$W" '^8\.[0-9]-8\.[0-9]$'
assert_eq "  PHPCS gets it" "$(tv)" "testVersion $W|plan"
assert_eq "DRUPILOT_PHPCS_TEST_VERSION wins" "$(tv DRUPILOT_PHPCS_TEST_VERSION=8.1-)" "testVersion 8.1-|explicit"
# --fix leaves the comment sniffs whose fixes do harm to the report (the site
# test "El Fogon": empty doc comments, a second @file, "// If (module_exists(").
printf '#!/bin/sh\necho "$*" >> "%s/cbf"\n' "$T_TMP" > "$R/vendor/bin/phpcbf"; chmod +x "$R/vendor/bin/phpcbf"
t_run env PATH="$B:$PATH" "$T_SH" "$T_REPO/scripts/analysis/run-phpcs.sh" --subject "$S" --fix --json
W=Drupal.Commenting.ClassComment,Drupal.Commenting.FileComment,Drupal.Commenting.FunctionComment,Drupal.Commenting.InlineComment
X="$(tr ' ' '\n' < "$T_TMP/cbf" | sed -n '/^--exclude=/p')|$(tr ' ' '\n' < "$T_TMP/calls" | sed -n '/^--exclude/p')"
assert_eq "--fix: phpcbf gets the exclusions, phpcs does not" "$X" \
  "--exclude=$W|"  # portability-ok: phpcbf's option, not grep's
t_done
