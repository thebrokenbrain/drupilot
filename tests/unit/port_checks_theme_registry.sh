#!/usr/bin/env bash
# The port-safety checks theme-registry, tabledrag-attach, bytesize-null , config-install-missing
# and form-callback-missing
# (the site test "El Fogon", 10.6 -> 12: three of five modules lost the
# variables of their templates on Drupal 12 with no error, and no drupilot
# tool said so), Docker-free:
# - a template_preprocess_HOOK() with no initial preprocess, a hook_theme()
#   file nothing loads, a Views theme_file and a removed theme hook: errors;
# - the ported form, a variable called 'file', a commented line and a range
#   that ends at Drupal 11: nothing;
# - a table that attaches tabledrag by hand, and a NULL size.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
PS="$T_REPO/scripts/analysis/check-port-safety.sh"
M="$T_TMP/m"; mkdir -p "$M/src/Plugin/views/style" "$M/src/Hook" "$M/includes"
info() { printf 'name: M\ntype: module\ncore_version_requirement: %s\n' "$1" > "$M/m.info.yml"; }
info '^10.3 || ^11 || ^12'
cat > "$M/m.module" <<'PHP'
<?php
/**
 * Implements hook_theme().
 */
function m_theme() {
  return array(
    'm_list' => array(
      'file' => 'includes/m.list.inc',
      'variables' => array('items' => [], 'file' => NULL),
    ),
    'm_ok' => [
      'variables' => [
        'rows' => [
          'x' => 1,
        ],
      ],
      'initial preprocess' => 'template_preprocess_m_ok',
    ],
    'm_line' => ['variables' => ['file' => NULL], 'initial preprocess' => 'template_preprocess_m_line'],
  );
}
function template_preprocess_m_ok(&$v) {}
function template_preprocess_m_line(&$v) {}
function template_preprocess_m_own(array &$v) {}
// 'block_content_add_list'
function m_page() { return ['#theme' => 'block_content_add_list']; }
PHP
printf '<?php\nfunction template_preprocess_m_list(&$v) {}\n' > "$M/includes/m.list.inc"
printf '<?php\nnamespace Drupal\\m\\Plugin\\views\\style;\n/**\n * @ViewsStyle(\n *   id = "s",\n *   theme = "m_s",\n *   theme_file = "m.inc",\n * )\n */\nclass S {}\n' > "$M/src/Plugin/views/style/S.php"
run() { DRUPILOT_TARGET_MAJOR="$T" t_run "$T_SH" "$PS" --subject "$M" --no-diff --checks "$1" --json; }
f() { printf '%s|%s' "$T_RC" "$(jq -c '[.findings[] | [.file, .line]]' "$T_OUT")"; }
T=12; run theme-registry
assert_eq "every silent loss, and only those" "$(f)" \
  '3|[["includes/m.list.inc",2],["m.module",8],["m.module",24],["m.module",26],["src/Plugin/views/style/S.php",7]]'
assert_match "  the function: the key to write" "$(jq -r '.findings[2].message' "$T_OUT")" "'initial preprocess' => 'template_preprocess_m_own'"
assert_match "  the theme hook: its replacement" "$(jq -r '.findings[3].message' "$T_OUT")" 'Use entity_add_list'
info '^10.3 || ^11'; T=11; run theme-registry
assert_eq "a range that ends at Drupal 11: nothing" "$(f)" '0|[]'

# The ported module: a hook class, the include file loaded by the .module.
rm -rf "$M/src/Plugin"; info '^11.4 || ^12'
printf "<?php\nrequire_once __DIR__ . '/includes/m.list.inc';\n" > "$M/m.module"
cat > "$M/src/Hook/MHooks.php" <<'PHP'
<?php
namespace Drupal\m\Hook;
class MHooks {
  #[Hook('theme')]
  public function theme(): array {
    $items['m_list'] = [
      'file' => 'includes/m.list.inc',
      'initial preprocess' => 'template_preprocess_m_list',
    ];
    return $items;
  }
}
PHP
T=12; run theme-registry
assert_eq "the ported form: nothing" "$(f)" '0|[]'

# tabledrag-attach and bytesize-null.
printf '<?php\nfunction m_t($t, $file) {\n  drupal_attach_tabledrag($t, []);\n  // drupal_attach_tabledrag($t, []);\n  $a = ByteSizeMarkup::create($file->getSize());\n  $b = ByteSizeMarkup::create($file->getSize() ?? 0);\n  return $t;\n}\n' > "$M/m.module"
run tabledrag-attach,bytesize-null
assert_eq "tabledrag by hand and a size that can be NULL: warnings" "$(f)|$(jq -c '[.findings[].check]' "$T_OUT")" \
  '0|[["m.module",3],["m.module",5]]|["tabledrag-attach","bytesize-null"]'
printf '<?php\nfunction m_t($t) {\n  $t["#attributes"]["data-drupal-tabledrag"] = "x";\n  drupal_attach_tabledrag($t, []);\n}\n' > "$M/m.module"
run tabledrag-attach
assert_eq "with the attribute: nothing" "$(f)" '0|[]'

# config-install-missing: a dependency core stopped installing in 11.3.
mkdir -p "$M/config/install"
printf 'dependencies:\n  config:\n    - field.storage.node.body\n    - node.type.m\nid: node.m.body\n' > "$M/config/install/field.field.node.m.body.yml"
printf 'name: M\n' > "$M/config/install/a.first.yml"  # (a file with no match before it)
run config-install-missing
assert_eq "config/install on field.storage.node.body: a warning" "$(f)" '0|[["config/install/field.field.node.m.body.yml",3]]'
printf 'id: node.body\n' > "$M/config/install/field.storage.node.body.yml"
run config-install-missing
assert_eq "  not when the extension ships it" "$(f)" '0|[]'

# form-callback-missing: a submit handler the extension never shipped.
cat > "$M/m.module" <<'PHP'
<?php
function m_form_alter(&$form) {
  $form['#submit'][] = 'm_form_submit';
  $form['#validate'][] = 'm_form_validate';
  $form['x'] = ['#process' => ['other_process', 'm_gone_process']];
  // $form['#submit'][] = 'm_old_submit';
}
function m_form_validate() {}
PHP
run form-callback-missing
assert_eq "form callbacks no file defines" "$(f)" '0|[["m.module",3],["m.module",5]]'
t_done
