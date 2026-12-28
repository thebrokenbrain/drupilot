#!/usr/bin/env bash
# subject_dependency_floor (scripts/lib/subject.sh) and the core strategy: a
# module cannot keep a floor below the one of an extension of the same root it
# depends on (the 1.3 site test: acme_contact '^11.4 || ^12' needs acme_core
# '^11.5 || ^12'), nor a theme below its custom base theme; a dependency that
# keeps no previous major gives its first leg above it; core and contrib-less
# dependencies, a loose subject and a lower floor change nothing.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
R="$T_TMP/site"; C="$R/web/modules/custom"; TH="$R/web/themes/custom"
mkdir -p "$R/web/core/lib" "$R/web/core/modules/node" "$C/a" "$C/b" "$C/c" "$C/d" "$TH/base" "$TH/front"
printf '<?php\n' > "$R/web/core/lib/Drupal.php"
printf '{"require": {"drupal/core-recommended": "^12"}}\n' > "$R/composer.json"
printf 'name: node\ntype: module\ncore_version_requirement: ^12\n' > "$R/web/core/modules/node/node.info.yml"
info() { printf 'name: %s\ntype: %s\ncore_version_requirement: %s\n%s\n' "$2" "$3" "$4" "${5:-}" > "$1/$2.info.yml"; }
info "$C/a" a module "'^11.5 || ^12'"
info "$C/b" b module "^11.4 || ^12" "dependencies:
  - drupal:node
  - a:a"
info "$C/c" c module "^12"
info "$C/d" d module "^11.3 || ^12" "dependencies: [c:c, drupal:node]"
info "$TH/base" base theme "^11.4 || ^12" "base theme: stable9"
info "$TH/front" front theme "^11.3 || ^12" "base theme: base"
assert_eq "a dependency of the root that starts higher" "$(subject_dependency_floor "$C/b" 11)" \
  "$(printf "11.5\tit depends on a, whose core range '^11.5 || ^12' starts at 11.5")"
assert_eq "a dependency that keeps no previous major: its first leg above" "$(subject_dependency_floor "$C/d" 11 | cut -f1)" "12.0"
assert_eq "a custom base theme" "$(subject_dependency_floor "$TH/front" 11 | cut -f1)" "11.4"
assert_eq "a base theme or a core module not under the root (outside core): nothing" "$(subject_dependency_floor "$TH/base" 11)" ""
assert_eq "no dependency: nothing" "$(subject_dependency_floor "$C/a" 11)" ""
mkdir -p "$T_TMP/loose"; cp "$C/b/b.info.yml" "$T_TMP/loose/b.info.yml"
assert_eq "a loose subject: nothing" "$(subject_dependency_floor "$T_TMP/loose" 11)" ""
assert_eq "the strategy names it" \
  "$(grep -c 'subject_dependency_floor "\$subject" "\$prev"' "$T_REPO/scripts/lib/strategy.sh")" "1"
t_done
