#!/usr/bin/env bash
# The port-safety checks removed-usage, entity-query-access-check,
# plugin-manager-attribute and list-builder-operations, and theme-settings.php
# in hook-not-collected (the site test "La Marea", 9.5 -> 12: the assessment
# counted the Twig and jQuery breaks and no worklist item named them, and no
# tool saw the rest), Docker-free:
# - every use, with its line, on a target that has it removed;
# - comments, the ported forms, a library the extension ships and a target
#   below removed_in: nothing.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
PS="$T_REPO/scripts/analysis/check-port-safety.sh"
M="$T_TMP/m"; mkdir -p "$M/js" "$M/templates" "$M/src/Entity"
info() { printf 'name: M\ntype: module\ncore_version_requirement: %s\n' "$1" > "$M/m.info.yml"; }
run() { DRUPILOT_TARGET_MAJOR="$T" t_run "$T_SH" "$PS" --subject "$M" --no-diff --checks "$1" --json; }
f() { printf '%s|%s' "$T_RC" "$(jq -c '[.findings[] | [.file, .line, .severity]]' "$T_OUT")"; }

# --- removed-usage ----------------------------------------------------------------
info '^9 || ^10 || ^11 || ^12'; T=12
cat > "$M/js/a.js" <<'JS'
// $('a').once('x');
/* $.cookie('a');
   $.trim(b); */
$('a', context).once('m').each(f);
if ($.cookie('letra') === $.trim(v)) {}
once('m', 'a', context); s.trim(); once.remove('m', 'a');
JS
printf 'x=1;b.items=a.isArray(c)?1:0;a.isFunction(g)\n' > "$M/js/lib.min.js"
cat > "$M/templates/m.html.twig" <<'TWIG'
{# {% spaceless %} and
   {% filter upper %} #}
{% spaceless %}
{% for a in b if a.c %}
{% apply spaceless %}{% for a in b|filter(a => a.if) %}
TWIG
printf '{%% if teaser %%}\n{{ metadata }}\n{{ content.teaser }} {{ my_teaser }} {{ "teaser" }}\n' > "$M/templates/node--x.html.twig"
printf "services:\n  m.c:\n    tags:\n      - { name: drush.command }\n  m.d:\n    arguments: ['@entity.manager']\n  # '@entity.manager'\n" > "$M/m.services.yml"
printf "b:\n  js:\n    //cdn.example/bootstrap/3.3.7/js/bootstrap.min.js: {}\n" > "$M/m.libraries.yml"
printf "<?php\n// \$container->get('entity.manager')\n\$container->get('entity.manager');\nif (\$variables['teaser']) {}\n\$container->get('entity_type.manager');\n" > "$M/m.module"
run removed-usage
assert_eq "every removed use, its line; a warning where the use may be fine; comments and the new forms aside" "$(f)" \
  '3|[["js/a.js",4,"error"],["js/a.js",5,"error"],["js/a.js",5,"error"],["js/lib.min.js",1,"warn"],["m.libraries.yml",3,"warn"],["m.module",3,"error"],["m.module",4,"warn"],["m.services.yml",4,"warn"],["m.services.yml",6,"error"],["templates/m.html.twig",3,"error"],["templates/m.html.twig",4,"error"],["templates/node--x.html.twig",1,"warn"],["templates/node--x.html.twig",2,"warn"]]'
assert_match "  the message names the use and the way out" "$(jq -r '.findings[0].message' "$T_OUT")" "jquery-once: .*core/once"
touch "$M/js/jquery.once.min.js"; run removed-usage
assert_eq "a library the extension ships is no use of core's" "$(jq '[.findings[] | select(.message | startswith("jquery-once"))] | length' "$T_OUT")" 0
rm -f "$M/js/jquery.once.min.js"
info '^9 || ^10'; T=10; run removed-usage
assert_eq "a port to Drupal 10: only what Drupal 10 removed" "$(jq -c '[.findings[].message | sub(":.*"; "")] | unique' "$T_OUT")" \
  '["entity-manager-service","jquery-cookie","jquery-once","twig-tags"]'
rm -rf "$M/js" "$M/templates" "$M/m.services.yml" "$M/m.libraries.yml"

# --- entity-query-access-check ------------------------------------------------------
info '^11.4 || ^12'; T=12
printf "<?php\n/**\n * @ContentEntityType(\n *   id = \"loan\",\n *   label = \"L\",\n * )\n */\nclass Loan {}\n" > "$M/src/Entity/Loan.php"
cat > "$M/m.module" <<'PHP'
<?php
function m_cron() {
  $a = \Drupal::entityQuery('loan')->notExists('x')->execute();
  $b = \Drupal::entityQuery('node')
    ->condition('type', 'a;b')
    ->accessCheck(FALSE)->execute();
  $c = \Drupal::entityQuery('node')
    ->condition('type', 'a')
    ->count()->execute();
  $d = \Drupal::entityQuery('block')->execute();
}
function m_split() {
  $q = \Drupal::entityQuery('user');
  $q->condition('a', 1);
  return $q->execute();
}
function m_split_ok() {
  $q = \Drupal::entityQuery('user');
  $q->accessCheck(TRUE);
  return $q->execute();
}
function m_return() {
  return \Drupal::entityQuery('user');
}
PHP
run entity-query-access-check
assert_eq "a content entity query run without accessCheck(), also over lines or kept in a variable; a config entity, a returned query: nothing" \
  "$(f)" '3|[["m.module",3,"error"],["m.module",7,"error"],["m.module",13,"error"]]'

# --- plugin-manager-attribute -------------------------------------------------------
pm() { printf "<?php\nnamespace Drupal\\\\m;\n%s\nclass P extends DefaultPluginManager {\n  public function __construct(\$n, \$c, \$h) {\n    parent::__construct('Plugin/T', \$n, \$h,\n      %s);\n  }\n}\n" "$1" "$2" > "$M/src/P.php"; }
printf '<?php\n' > "$M/m.module"
pm '' "'Drupal\\m\\TI', 'Drupal\\m\\Annotation\\T'"; run plugin-manager-attribute
assert_eq "an annotation class alone, as a string" "$(f)" '3|[["src/P.php",6,"error"]]'
pm 'use Drupal\m\Annotation\T;' 'TI::class, T::class'; run plugin-manager-attribute
assert_eq "  as an imported class" "$(f)" '3|[["src/P.php",6,"error"]]'
pm 'use Drupal\m\Annotation\T;' 'TI::class, \Drupal\m\Attribute\T::class, T::class'; run plugin-manager-attribute
assert_eq "  with its attribute class: nothing" "$(f)" '0|[]'

# --- list-builder-operations --------------------------------------------------------
lb() { printf "<?php\nclass L extends EntityListBuilder {\n  protected function getDefaultOperations(EntityInterface \$entity%s) {\n    return parent::getDefaultOperations(\$entity%s);\n  }\n}\n" "$1" "$2" > "$M/src/L.php"; }
lb ', \Drupal\Core\Cache\CacheableMetadata $cacheability' ''; run list-builder-operations
assert_eq "what Rector writes: the required parameter (fatal on 11.4) and the parent call (12)" "$(f)" '3|[["src/L.php",3,"error"],["src/L.php",4,"error"]]'
lb ', ?CacheableMetadata $cacheability = NULL' ', $cacheability ?? new CacheableMetadata()'; run list-builder-operations
assert_eq "  the form every core accepts: nothing" "$(f)" '0|[]'
info '^12'; lb ', CacheableMetadata $cacheability' ', $cacheability'; run list-builder-operations
assert_eq "  the required parameter in a range that starts at 12: nothing" "$(f)" '0|[]'

# --- hook-not-collected: theme-settings.php -----------------------------------------
H="$T_TMP/t"; mkdir -p "$H"; printf 'name: H\ntype: theme\nbase theme: false\ncore_version_requirement: ^11.4 || ^12\n' > "$H/h.info.yml"
printf '<?php\nfunction h_form_system_theme_settings_alter(&$form, $form_state) {}\nfunction h_helper() {}\n' > "$H/theme-settings.php"
M="$H"; run hook-not-collected
assert_eq "theme-settings.php: its hook no longer runs on Drupal 12" "$(f)" '3|[["theme-settings.php",2,"error"]]'
mv "$H/theme-settings.php" "$H/h.theme"; run hook-not-collected
assert_eq "  in the .theme file: nothing" "$(f)" '0|[]'
t_done
