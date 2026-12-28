#!/usr/bin/env bash
# php_declare_first (scripts/lib/phpcs.sh): the layout phpcbf (drupal/coder's
# fully-qualified-name fixer) leaves in a file without a use statement, a use
# above declare(strict_types=1), is put back in order, byte for byte as a
# developer writes it; any other file is left as it is, the declare is never
# duplicated or lost, and both phpcbf runners call it.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
D="$T_TMP/m"; mkdir -p "$D"
printf '%s\n' '<?php' '' '/**' ' * @file' ' * Install hooks.' ' */' '' 'use Drupal\Core\Extension\Requirement\RequirementSeverity;' '' 'declare(strict_types=1);' '' '/**' ' * Doc.' ' */' 'function f(): int { return 1; }' > "$D/a.install"
printf '%s\n' '<?php' '' '/**' ' * @file' ' * Install hooks.' ' */' '' 'declare(strict_types=1);' '' 'use Drupal\Core\Extension\Requirement\RequirementSeverity;' '' '/**' ' * Doc.' ' */' 'function f(): int { return 1; }' > "$T_TMP/want"
cp "$T_TMP/want" "$D/ok.module"
printf '%s\n' '<?php' '' 'namespace X;' '' 'use A\B;' '' 'class C {}' > "$D/C.php"; cp "$D/C.php" "$T_TMP/C.php"
assert_eq "the repaired file is printed" "$(php_declare_first "$D/a.install" "$D/ok.module" "$D/C.php" "$D/missing")" "$D/a.install"
assert_file_eq "  in order, as a developer writes it" "$D/a.install" "$T_TMP/want"
assert_file_eq "a file already in order is left alone" "$D/ok.module" "$T_TMP/want"
assert_file_eq "so is one without a declare" "$D/C.php" "$T_TMP/C.php"
assert_eq "  one declare, no temp file left" "$(grep -c '^declare' "$D/a.install")|$(find "$D" -name '*drupilot*' | wc -l | tr -d ' ')" "1|0"
assert_eq "a second run changes nothing" "$(php_declare_first "$D/a.install")" ""
assert_eq "run-phpcs.sh and the post-edit hook call it after phpcbf" \
  "$(grep -c 'php_declare_first' "$T_REPO/scripts/analysis/run-phpcs.sh")|$(grep -c 'php_declare_first' "$T_REPO/hooks/scripts/post-edit-lint.sh")" "1|1"
t_done
