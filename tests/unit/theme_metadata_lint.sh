#!/usr/bin/env bash
# lint-extension-metadata.sh theme-base and theme-libraries: a theme with no
# `base theme:` key, or whose base theme is nowhere in core or the site, cannot
# be installed (error); a core theme the target removed (stable9 for Drupal
# 12) is left to the removals scan; one of the theme's own libraries that its
# libraries.yml does not define is an error; a module is never checked.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
L="$T_REPO/scripts/analysis/lint-extension-metadata.sh"
R="$T_TMP/site"; TH="$R/web/themes/custom"
mkdir -p "$R/web/core/lib" "$R/web/core/themes/stark" "$TH/t" "$R/web/modules/custom/mo"
printf '<?php\n' > "$R/web/core/lib/Drupal.php"
printf '{"require": {"drupal/core-recommended": "^12"}}\n' > "$R/composer.json"
printf 'name: Stark\ntype: theme\nbase theme: false\n' > "$R/web/core/themes/stark/stark.info.yml"
lint() { t_run env DRUPILOT_TARGET_MAJOR=12 "$T_SH" "$L" --subject "$1" --checks theme-base,theme-libraries --json --no-write; jq -c '[.findings[] | [.check, .severity, .line]]' "$T_OUT"; }
printf 'name: T\ntype: theme\ncore_version_requirement: ^12\nlibraries:\n  - t/global\n  - t/gone\n  - core/drupal\n' > "$TH/t/t.info.yml"
printf 'global:\n  css:\n    theme:\n      css/a.css: {}\n' > "$TH/t/t.libraries.yml"
assert_eq "no base theme key, and one of its own libraries undefined" "$(lint "$TH/t")" '[["theme-base","error",1],["theme-libraries","error",6]]'
printf 'name: T\ntype: theme\nbase theme: stark\ncore_version_requirement: ^12\n' > "$TH/t/t.info.yml"
assert_eq "a core base theme: nothing" "$(lint "$TH/t")" '[]'
printf 'name: T\ntype: theme\nbase theme: missing_base\ncore_version_requirement: ^12\n' > "$TH/t/t.info.yml"
assert_eq "a base theme nowhere in core or the site: an error on its line" "$(lint "$TH/t")" '[["theme-base","error",3]]'
printf 'name: T\ntype: theme\nbase theme: stable9\ncore_version_requirement: ^12\n' > "$TH/t/t.info.yml"
assert_eq "a core theme Drupal 12 removed: left to the removals scan" "$(lint "$TH/t")" '[]'
printf 'name: Mo\ntype: module\ncore_version_requirement: ^12\n' > "$R/web/modules/custom/mo/mo.info.yml"
assert_eq "a module: never checked" "$(lint "$R/web/modules/custom/mo")" '[]'
# A library attached inside a Twig comment is no dependency (the site test "El
# Fogon": 'classy' reported from a line that was commented out).
mkdir -p "$TH/t/templates"; printf 'name: T\ntype: theme\nbase theme: false\ncore_version_requirement: ^12\n' > "$TH/t/t.info.yml"
printf '%s\n' "{# {{ attach_library('classy/node') }} #}" '{# more' "{{ attach_library('gone_one/x') }} #} {{ attach_library('real_one/x') }}" > "$TH/t/templates/a.html.twig"
t_run env DRUPILOT_TARGET_MAJOR=12 "$T_SH" "$L" --subject "$TH/t" --checks undeclared-deps --json --no-write
assert_eq "attach_library() in a Twig comment is not a dependency, one outside is" \
  "$(jq -r '[.findings[].message | capture("contrib module .(?<m>[a-z_]+)").m] | join(",")' "$T_OUT")" "real_one"
t_done
