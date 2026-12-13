#!/usr/bin/env bash
# verify-core-matrix.sh guarded_calls: the DeprecationHelper calls whose new
# callable a core never runs (the 1.1 contrib test, comment_notify: its 11.4 leg
# failed on ModuleWeight, an 11.5 class drupal-rector had guarded). A guard for
# a version the core already has protects nothing there.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
eval "$(sed -n '/^guarded_calls() {$/,/^}$/p' "$T_REPO/scripts/analysis/verify-core-matrix.sh")"
SUBJECT_PHYS="$T_TMP/m"; mkdir -p "$SUBJECT_PHYS/src" "$SUBJECT_PHYS/vendor/x"
cat > "$SUBJECT_PHYS/m.install" <<'PHP'
<?php
function m_install() {
  DeprecationHelper::backwardsCompatibleCall(\Drupal::VERSION, '11.5.0', fn() => \Drupal::service(ModuleWeight::class)->set('m', 10), fn() => module_set_weight('m', 10));
  \Drupal::service(ModuleWeight::class)->set('m', 10);
}
PHP
cat > "$SUBJECT_PHYS/src/A.php" <<'PHP'
<?php
$a = DeprecationHelper::backwardsCompatibleCall(
  \Drupal::VERSION,
  '11.3.0',
  fn() => f(')'),
  fn() => g(),
);
h();
PHP
cp "$SUBJECT_PHYS/m.install" "$SUBJECT_PHYS/vendor/x/x.install"
assert_json_eq "on 11.2 both guards apply, each over its own lines; vendor is left out" "$(guarded_calls 11.2.0)" \
  '[{"file":"m.install","first":3,"last":3},{"file":"src/A.php","first":2,"last":7}]'
assert_json_eq "on 11.4 only the 11.5 guard does" "$(guarded_calls 11.4.14)" '[{"file":"m.install","first":3,"last":3}]'
assert_json_eq "on 11.5 the new callable runs: no guard" "$(guarded_calls 11.5.0)" '[]'
assert_json_eq "no core version: no guard" "$(guarded_calls "")" '[]'
rm -rf "$SUBJECT_PHYS"; mkdir -p "$SUBJECT_PHYS"; printf '<?php\n' > "$SUBJECT_PHYS/m.module"
assert_json_eq "a subject without the helper" "$(guarded_calls 11.4.14)" '[]'
t_done
