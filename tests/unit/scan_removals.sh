#!/usr/bin/env bash
# scan-removals.sh (T-M6-04, 04-R14, ADR 0031):
# - the d11_for_d12 fixture for T 12, offline, equals
#   tests/golden/removals/d11_for_d12.t12-offline.json on the snapshot its
#   golden.json pins (T-M6-01), and the scan writes nothing in the subject;
# - the detectors: drupal:NAME and a bare NAME are core's, PROJECT:NAME is
#   not; a dependency on a module removed with no replacement and a reference
#   to its namespace (or its Tests namespace) are hard breaks; a removed
#   library as a list item, a key, a flow-sequence item or a quoted name;
#   flow sequences on one line (with a comment) or several; composer.json's
#   require of the replacement (a module's or a base theme's); an announced
#   namespace move is a note (T 11), and a hard break once a major of (S, T]
#   removes its module (T 12); the majors scanned are (S, T]; a test's
#   $defaultTheme naming a removed theme is a test update (a warning);
# - the release feed (a cached copy, no network): a covering release is a
#   rewrite, none a block, a beta counts only in a preview; in deterministic
#   mode the answer is frozen in the root's lock per project and range, and
#   reused only for the same pre-release status; DRUPILOT_DETERMINISTIC=false
#   asks the feed again; --offline reads neither the feed nor the lock;
#   release_history_rows and release_covering on their own;
# - the CLI: --help, an unknown flag, a missing subject.
# Docker-free and network-free.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
SR="$T_REPO/scripts/analysis/scan-removals.sh"
G="$T_REPO/tests/golden/removals"
DRUPILOT_VERSION_DATA_DIR="$T_REPO/tests/fixtures/data-snapshots/$(jq -r .data_hash "$G/golden.json")"
export DRUPILOT_VERSION_DATA_DIR

# The fixture's golden.
cp -R "$T_REPO/tests/fixtures/d11_for_d12" "$T_TMP/d11_for_d12"
assert_tree_unchanged "d11_for_d12, T 12, offline: the subject is left as it was" "$T_TMP/d11_for_d12" \
  "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --source 11 --range '^11.3 || ^12' --offline --json
t_run "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --source 11 --range '^11.3 || ^12' --offline --json
assert_eq "  exit 0" "$T_RC" "0"
assert_json_eq "  the golden" "$(cat "$T_OUT")" "$(cat "$G/d11_for_d12.t12-offline.json")"
t_run "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --offline --json
assert_eq "  without a plan: S = T - 1, C = targets/12.json's target-only range" \
  "$(jq -c '[.source_major, .majors, .range, (.findings | length)]' "$T_OUT")" '[11,[12],"^12",6]'
t_run "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --source 11 --range '^11.3 || ^12' --offline
assert_eq "  without --json: the finding ids on STDOUT, a summary on STDERR" \
  "$T_RC|$(sed -n '1p' "$T_OUT")|$(grep -c 'hard breaks: base-theme-removed claro' "$T_ERR" || true)" \
  "0|dependency-removed:contact	d11_for_d12.info.yml:8	verify|1"

# Configuration the extension installs (the site test "El Fogon": faq's body
# field is text_with_summary, gone from core in 12, and nothing said so).
K="$T_TMP/k"; mkdir -p "$K/config/install" "$K/config/optional"
printf 'name: K\ntype: module\ncore_version_requirement: ^11.5 || ^12\ndependencies:\n  - drupal:node\n' > "$K/k.info.yml"
printf 'dependencies:\n  config:\n    - node.type.k\n  module:\n    - contact\n    - text\nfield_type: text_with_summary\n' > "$K/config/install/field.field.node.k.body.yml"
printf 'type: contact\nname: Contact\n' > "$K/config/install/node.type.contact.yml"
printf 'field_type: text_with_summary\n' > "$K/config/optional/field.field.node.k.b.yml"
t_run "$T_SH" "$SR" --subject "$K" --target 12 --source 11 --offline --json
assert_eq "config/install: a removed module and a removed field type, not a node type of that name" \
  "$(jq -c '[.findings[] | [.name, .file, .line, .action]]' "$T_OUT")" \
  '[["contact","config/install/field.field.node.k.body.yml",5,"verify"],["text_with_summary","config/install/field.field.node.k.body.yml",7,"verify"]]'
printf '  - contact:contact\n  - text_with_summary:text_with_summary\n' >> "$K/k.info.yml"
t_run "$T_SH" "$SR" --subject "$K" --target 12 --source 11 --offline --json
assert_eq "  nothing once the info.yml names their projects" "$(jq -c '.findings' "$T_OUT")" '[]'

# The detectors, for T 11 from S 10 (the 11.0 removals).
M="$T_TMP/m"; mkdir -p "$M/templates" "$M/src" "$M/vendor/x" "$M/modules/m_sub"
cat > "$M/m.info.yml" <<'EOF'
name: M
type: module
core_version_requirement: ^10.3
dependencies:
  - drupal:forum
  - 'book (>=10.1)'
  - tracker:tracker
  - drupal:help_topics
libraries-override:
  core/modernizr: false
EOF
printf 'name: S\ntype: module\ndependencies: [drupal:node, drupal:statistics]\n' > "$M/modules/m_sub/m_sub.info.yml"
printf 'x:\n  dependencies:\n    - core/drupal\n    - "core/es6-promise"\n' > "$M/m.libraries.yml"
printf '{{ attach_library("core/drupal.customevent") }}\n' > "$M/templates/m.html.twig"
printf '<?php\n\nuse Drupal\\help_topics\\HelpTopicDiscovery;\nuse Drupal\\text\\Plugin\\Field\\FieldType\\TextWithSummaryItem;\n' > "$M/src/A.php"
printf 'dependencies:\n  - drupal:action\n' > "$M/vendor/x/x.info.yml"
printf '{"require": {"drupal/book": "^2"}}\n' > "$M/composer.json"
t_run "$T_SH" "$SR" --subject "$M" --target 11 --source 10 --range '^10.3 || ^11' --offline --json
assert_eq "T 11 from S 10: the majors (10, 11]" "$(jq -c '.majors' "$T_OUT")" '[11]'
assert_eq "  each finding: detector, name, file, line, action" \
  "$(jq -c '[.findings[] | [.detector, .name, .file, .line, .action]]' "$T_OUT")" \
  '[["dependency-removed","forum","m.info.yml",5,"verify"],["dependency-removed","book","m.info.yml",6,"composer-required"],["dependency-removed","help_topics","m.info.yml",8,"hard-break"],["library-removed","core/modernizr","m.info.yml",10,"hard-break"],["library-removed","core/es6-promise","m.libraries.yml",4,"hard-break"],["dependency-removed","statistics","modules/m_sub/m_sub.info.yml",3,"verify"],["dependency-removed","help_topics","src/A.php",3,"hard-break"],["namespace-move","TextWithSummaryItem","src/A.php",4,"note"],["library-removed","core/drupal.customevent","templates/m.html.twig",1,"hard-break"]]'
assert_eq "  the severities: verify a warning, a note info, a hard break an error" \
  "$(jq -c '[.findings[] | .severity] | unique' "$T_OUT")|$(jq -c '[.findings[] | select(.action == "note") | .severity]' "$T_OUT")" \
  '["error","info","warning"]|["info"]'
assert_eq "  a module dependency composer.json already requires: a warning, its info.yml still names core's (the 1.3 site test)" \
  "$(jq -c '[.findings[] | select(.action == "composer-required") | [.kind // "module", .severity]]' "$T_OUT")" '[["module","warning"]]'
assert_eq "  the hard breaks, one per detector and name" "$(jq -c '[.hard_breaks[] | [.id, .name, .files]]' "$T_OUT")" \
  '[["dependency-removed","help_topics",["m.info.yml","src/A.php"]],["library-removed","core/drupal.customevent",["templates/m.html.twig"]],["library-removed","core/es6-promise",["m.libraries.yml"]],["library-removed","core/modernizr",["m.info.yml"]]]'
assert_eq "  a note is not a core removal" "$(jq -c '[.core_removals[] | .detector] | index("namespace-move")' "$T_OUT")" "null"
t_run "$T_SH" "$SR" --subject "$M" --target 11 --source 11 --offline --json
assert_eq "S = T: no major to scan, only T's namespace moves" "$(jq -c '[.majors, [.findings[] | .detector]]' "$T_OUT")" '[[],["namespace-move"]]'

# T 12: flow sequences, the Tests namespace, a moved class whose module is
# removed, a base theme its contrib project already provides.
N="$T_TMP/n"; mkdir -p "$N/src" "$N/tests/src/Kernel" "$N/themes/nt"
cat > "$N/n.info.yml" <<'EOF'
name: N
type: module
dependencies: [drupal:contact] # needed for the form
install: [
  drupal:history,
  'drupal:ban'
]
EOF
printf 'x:\n  dependencies: [core/drupal, core/internal.backbone]\ny:\n  dependencies:\n    - core/js-cookie # cookies\n' > "$N/n.libraries.yml"
printf 'name: NT\ntype: theme\nbase theme: claro\nlibraries: [core/internal.underscore]\n' > "$N/themes/nt/nt.info.yml"
printf '{"require": {"drupal/claro": "^3"}}\n' > "$N/composer.json"
printf '<?php\n\nuse Drupal\\Tests\\migrate_drupal\\Kernel\\d7\\MigrateDrupal7TestBase;\n' > "$N/tests/src/Kernel/MigTest.php"
printf '<?php\n\nuse Drupal\\text\\Plugin\\Field\\FieldType\\TextWithSummaryItem;\n' > "$N/src/X.php"
t_run "$T_SH" "$SR" --subject "$N" --target 12 --source 10 --range '^11.3 || ^12' --offline --json
assert_eq "T 12 from S 10: each finding" \
  "$(jq -c '[.findings[] | [.detector, .name, .file, .line, .action]]' "$T_OUT")" \
  '[["dependency-removed","contact","n.info.yml",3,"verify"],["dependency-removed","history","n.info.yml",5,"verify"],["dependency-removed","ban","n.info.yml",6,"verify"],["library-removed","core/internal.backbone","n.libraries.yml",2,"hard-break"],["library-removed","core/js-cookie","n.libraries.yml",5,"hard-break"],["dependency-removed","text_with_summary","src/X.php",3,"hard-break"],["migrate-drupal-usage","migrate_drupal","tests/src/Kernel/MigTest.php",3,"hard-break"],["base-theme-removed","claro","themes/nt/nt.info.yml",3,"composer-required"],["library-removed","core/internal.underscore","themes/nt/nt.info.yml",4,"hard-break"]]'
assert_match "  the moved class: what to do" "$(jq -r '.findings[] | select(.name == "text_with_summary") | .message' "$T_OUT")" \
  '^TextWithSummaryItem \(Drupal.text.Plugin\) is gone from core in 12.0 with the text_with_summary module, which the contrib project text_with_summary carries on'
assert_eq "  a base theme composer.json already requires: info, not a hard break" \
  "$(jq -c '[.findings[] | select(.name == "claro") | [.severity, .hard_break]]' "$T_OUT")|$(jq -c '[.hard_breaks[] | .id] | index("base-theme-removed")' "$T_OUT")" \
  '[["info",false]]|null'

# A test's $defaultTheme naming a removed theme (seven left core in 10.0):
# a test update, a warning, never a hard break nor a release lookup; a
# commented-out line and a theme core still ships are not findings.
D="$T_TMP/dt"; mkdir -p "$D/tests/src/Functional"
printf 'name: D\ntype: module\ncore_version_requirement: ^8 || ^9\n' > "$D/dt.info.yml"
cat > "$D/tests/src/Functional/GeneralTest.php" <<'EOF2'
<?php

namespace Drupal\Tests\dt\Functional;

class GeneralTest extends \Drupal\Tests\BrowserTestBase {
  protected $defaultTheme = 'seven';
  // protected $defaultTheme = 'classy';
}
EOF2
printf '<?php\nclass B {\n  protected string $defaultTheme = "claro";\n  protected $profile = "stable";\n}\n' > "$D/tests/src/Functional/B.php"
t_run "$T_SH" "$SR" --subject "$D" --target 11 --source 9 --range '^10 || ^11' --offline --json
assert_eq "a test's \$defaultTheme: a test update, a warning, no release looked up" \
  "$(jq -c '[.findings[] | [.detector, .name, .file, .line, .action, .severity, .hard_break, .replacement_available]]' "$T_OUT")" \
  '[["test-theme-removed","seven","tests/src/Functional/GeneralTest.php",6,"test-update","warning",false,null]]'
assert_match "  the message says what to name" "$(jq -r '.findings[0].message' "$T_OUT")" \
  '^the theme seven was removed from Drupal core in 10.0: a test that runs on it .* stark unless'
assert_eq "  a core removal, not a hard break" \
  "$(jq -c '[.core_removals[] | [.detector, .action, .hard_break]], .hard_breaks' "$T_OUT" | tr '\n' ' ')" \
  '[["test-theme-removed","test-update",false]] [] '
t_run "$T_SH" "$SR" --subject "$D" --target 12 --source 11 --range '^11.3 || ^12' --offline --json
assert_eq "  T 12: claro (removed in 12.0), with its core alternative" \
  "$(jq -c '[.findings[] | [.name, .action]]' "$T_OUT")|$(jq -r '.findings[0].message' "$T_OUT" | grep -c 'core has default_admin' || true)" \
  '[["claro","test-update"]]|1'

# A file awk cannot open is skipped, not the files after it (a non-root
# user: root reads it anyway).
U="$T_TMP/u"; mkdir -p "$U/src"
for i in 1 2 3 4 5 6; do printf '<?php\nuse Drupal\\migrate_drupal\\Plugin\\migrate\\source\\DrupalSqlBase;\n' > "$U/src/F$i.php"; done
chmod 000 "$U/src/F3.php"
t_run "$T_SH" "$SR" --subject "$U" --target 12 --source 11 --offline --json
chmod 644 "$U/src/F3.php"
assert_eq "an unreadable file: every other file still scanned" \
  "$(jq -c '[.findings[] | .file | select(. != "src/F3.php")]' "$T_OUT")" \
  '["src/F1.php","src/F2.php","src/F4.php","src/F5.php","src/F6.php"]'

# The release feed: a cached copy (fresh for a day), no network.
FEEDS="$(cache_dir)/release-history"; mkdir -p "$FEEDS"
feed() {  # feed PROJECT RELEASES... (each VERSION=CORE_COMPATIBILITY, published)
  local p="$1" r; shift
  { printf '<?xml version="1.0" encoding="utf-8"?>\n<project><short_name>%s</short_name><releases>\n' "$p"
    for r in "$@"; do printf '<release><name>%s %s</name><version>%s</version><status>published</status><core_compatibility>%s</core_compatibility></release>' "$p" "${r%%=*}" "${r%%=*}" "${r#*=}"; done
    printf '\n</releases></project>\n'; } > "$FEEDS/$p.xml"
  date +%s > "$FEEDS/$p.fetched"
}
feed contact '1.x-dev=&gt;11.3' '1.0.0=&gt;11.3'
feed claro '3.0.0=^11.5 || ^12'
assert_eq "release_history_rows: version, status, the decoded core_compatibility" \
  "$(release_history_rows "$FEEDS/contact.xml" | tr '\t' '|' | tr '\n' ' ')" "1.x-dev|published|>11.3 1.0.0|published|>11.3 "
assert_eq "release_covering: the first published, non-dev release covering every minor" \
  "$(release_history_rows "$FEEDS/contact.xml" | release_covering '^11.3 || ^12' 12 false)" \
  '{"available":true,"release":"1.0.0","core_compatibility":">11.3"}'
assert_eq "  ^11.5 || ^12 does not cover ^11.3 || ^12" \
  "$(release_history_rows "$FEEDS/claro.xml" | release_covering '^11.3 || ^12' 12 false | jq -c .available)" "false"
assert_eq "  a beta counts only in a preview" \
  "$(printf '2.0.0-beta1\tpublished\t^11.3 || ^12\n' | release_covering '^11.3 || ^12' 12 false | jq -c .available)|$(printf '2.0.0-beta1\tpublished\t^11.3 || ^12\n' | release_covering '^11.3 || ^12' 12 true | jq -c .release)" \
  'false|"2.0.0-beta1"'
assert_eq "  no release at all: unknown" "$(printf '' | release_covering '^11.3 || ^12' 12 false | jq -c .available)" '"unknown"'

ROOT="$T_TMP/root"; mkdir -p "$ROOT"
t_run "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --source 11 --range '^11.3 || ^12' --root "$ROOT" --json
assert_eq "online: contact rewritten (1.0.0 covers the range), claro still a decision" \
  "$(jq -c '[.findings[] | select(.replacement_project != null) | [.name, .action, .replacement_available, .covering_release]]' "$T_OUT")" \
  '[["contact","rewrite",true,"1.0.0"],["claro","decision",false,null]]'
assert_match "  the rewrite's message names both changes" "$(jq -r '.findings[0].message' "$T_OUT")" 'depend on contact:contact and require drupal/contact'
LOCK="$(DRUPILOT_PROJECT_DIR="$ROOT" lock_path)"
assert_eq "  the answers frozen in the root's lock per project and range, with the preview flag" \
  "$(jq -c '.replacements | [.contact["^11.3 || ^12"] | .available, .release, .preview] + [.claro["^11.3 || ^12"].available]' "$LOCK")" \
  '[true,"1.0.0",true,false]'
feed contact '1.0.0=^11.5 || ^12'
t_run "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --source 11 --range '^11.3 || ^12' --root "$ROOT" --json
assert_eq "deterministic: the frozen answer stands though the feed changed" "$(jq -r '.findings[0].action' "$T_OUT")" "rewrite"
t_run env DRUPILOT_DETERMINISTIC=false "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --source 11 --range '^11.3 || ^12' --root "$ROOT" --json
assert_eq "DRUPILOT_DETERMINISTIC=false: the feed again, nothing covers: blocked (an error)" \
  "$(jq -c '[.findings[0].action, .findings[0].severity]' "$T_OUT")" '["blocked","error"]'
t_run "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --source 11 --range '^11.5 || ^12' --root "$ROOT" --json
assert_eq "another range: its own answer, the other range's kept" \
  "$(jq -c '[.findings[0].action, .findings[0].covering_release]' "$T_OUT")|$(jq -c '.replacements.contact | [.["^11.5 || ^12"].release, .["^11.3 || ^12"].available]' "$LOCK")" \
  '["rewrite","1.0.0"]|["1.0.0",false]'
jq '.replacements.contact["^11.5 || ^12"] = {available: false, release: null, core_compatibility: null, preview: false}' "$LOCK" > "$T_TMP/l" && mv "$T_TMP/l" "$LOCK"
t_run "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --source 11 --range '^11.5 || ^12' --root "$ROOT" --json
assert_eq "  an answer frozen for another pre-release status is read again" "$(jq -r '.findings[0].action' "$T_OUT")" "rewrite"
t_run "$T_SH" "$SR" --subject "$T_TMP/d11_for_d12" --target 12 --source 11 --range '^11.3 || ^12' --root "$ROOT" --offline --json
assert_eq "--offline reads neither the feed nor the lock" "$(jq -c '[.findings[0].action, .offline]' "$T_OUT")" '["verify",true]'

# A removed core library a contrib project carries on (core/js-cookie: the
# change record names js_cookie; site test, acme_base): its steps, never a
# hard break; a library with no such project stays one. On the live data.
J="$T_TMP/jsc"; mkdir -p "$J"
printf 'name: J\ntype: theme\nbase theme: false\ncore_version_requirement: ^11.4\n' > "$J/j.info.yml"
printf 'global:\n  js:\n    a.js: {}\n  dependencies:\n    - core/js-cookie\n    - core/internal.backbone\n' > "$J/j.libraries.yml"
js() { t_run env -u DRUPILOT_VERSION_DATA_DIR "$T_SH" "$SR" --subject "$J" --target 12 --source 11 --range '^11.4 || ^12' --offline --json; }
js
assert_eq "a removed library with a contrib project: verify offline; without one: a hard break" \
  "$(jq -c '[.findings[] | [.name, .action, .severity, .hard_break]]' "$T_OUT")" \
  '[["core/js-cookie","verify","warning",false],["core/internal.backbone","hard-break","error",true]]'
printf '{"require": {"drupal/js_cookie": "^2"}}\n' > "$J/composer.json"; js
assert_eq "  composer.json requires it: a warning with the steps left" \
  "$(jq -c '.findings[] | select(.name == "core/js-cookie") | [.action, .severity, .replacement_library]' "$T_OUT")" '["composer-required","warning","js_cookie/js-cookie"]'
assert_match "  the steps" "$(jq -r '.findings[0].message' "$T_OUT")" 'use js_cookie/js-cookie instead, declare the dependency js_cookie:js_cookie in the info\.yml \(a site that already runs this extension also installs the js_cookie module\)$'
sed_inplace "$J/j.libraries.yml" 's#core/js-cookie#js_cookie/js-cookie#'; js
assert_eq "  the library replaced: nothing left of it" "$(jq -c '[.findings[].name]' "$T_OUT")" '["core/internal.backbone"]'

# The CLI.
assert_exit "--help: exit 0" 0 "$T_SH" "$SR" --help
assert_match "  it has a Usage section" "$(cat "$T_OUT")" 'Usage:'
assert_exit "an unknown flag: exit 1" 1 "$T_SH" "$SR" --nope
assert_exit "a missing subject: exit 1" 1 "$T_SH" "$SR" --subject "$T_TMP/none"
# A module moved to a contrib project, named only in code (training run 07,
# ckeditor_oembed: the port dropped drupal:ckeditor from info.yml while its
# plugins still extend a ckeditor class): its namespace is a dependency on
# the project, not a hard break; composer-required once composer.json
# requires it.
N="$T_TMP/contribns07"; mkdir -p "$N/src"
printf 'name: N\ntype: module\ncore_version_requirement: ^10.3\n' > "$N/n.info.yml"
printf '<?php\n\nnamespace Drupal\\n;\n\nuse Drupal\\forum\\ForumManagerInterface;\n' > "$N/src/B.php"
t_run "$T_SH" "$SR" --subject "$N" --target 11 --source 10 --range '^10.3 || ^11' --offline --json
assert_eq "a contrib-moved module named in code only: dependency-removed, verify (offline), not a hard break" \
  "$(jq -c '[.findings[] | [.detector, .name, .file, .line, .action]], [.core_removals[] | .hard_break]' "$T_OUT" | tr '\n' ' ')" \
  '[["dependency-removed","forum","src/B.php",5,"verify"]] [false] '
printf '{"require": {"drupal/forum": "^1"}}\n' > "$N/composer.json"
t_run "$T_SH" "$SR" --subject "$N" --target 11 --source 10 --range '^10.3 || ^11' --offline --json
assert_eq "  composer.json requires the project: composer-required, its use in code only an info note" \
  "$(jq -c '[.findings[] | [.action, .severity]]' "$T_OUT")" '[["composer-required","info"]]'
printf 'name: N\ntype: module\ncore_version_requirement: ^10.3\ndependencies:\n  - drupal:forum\n' > "$N/n.info.yml"
t_run "$T_SH" "$SR" --subject "$N" --target 11 --source 10 --range '^10.3 || ^11' --offline --json
assert_eq "  the info.yml that names it as core: a warning to resolve" \
  "$(jq -c '[.findings[] | [.file, .severity]]' "$T_OUT")" '[["n.info.yml","warning"],["src/B.php","info"]]'
printf 'name: N\ntype: module\ncore_version_requirement: ^10.3\ndependencies:\n  - forum:forum\n' > "$N/n.info.yml"
t_run "$T_SH" "$SR" --subject "$N" --target 11 --source 10 --range '^10.3 || ^11' --offline --json
assert_eq "  once it names the project, no warning is left" "$(jq -c '[.findings[] | select(.severity != "info")]' "$T_OUT")" '[]'

# The site's composer.json counts too (site test acme115: stable9 required at
# the root, the theme blocked).
S="$T_TMP/site"; mkdir -p "$S/web/core/lib" "$S/web/themes/custom/st"
printf '<?php\n' > "$S/web/core/lib/Drupal.php"
printf '{"require": {"drupal/core-recommended": "^12", "drupal/stable9": "^1"}}\n' > "$S/composer.json"
printf 'name: St\ntype: theme\nbase theme: stable9\ncore_version_requirement: ^11.4 || ^12\n' > "$S/web/themes/custom/st/st.info.yml"
t_run "$T_SH" "$SR" --subject "$S/web/themes/custom/st" --target 12 --source 11 --range '^11.4 || ^12' --offline --json
assert_eq "a base theme the site's composer.json requires: composer-required, no hard break" \
  "$(jq -c '[.findings[] | [.name, .action]], .hard_breaks' "$T_OUT" | tr '\n' ' ')" '[["stable9","composer-required"]] [] '

# next_major_removals: what the major after the target removes (the 1.1 site
# test: nothing said that toolbar, declared for 11.5, is gone in Drupal 12).
X="$T_TMP/nextmajor"; mkdir -p "$X"
printf 'name: X\ntype: module\ncore_version_requirement: ^11.5\ndependencies:\n  - drupal:toolbar\n  - drupal:node\n' > "$X/x.info.yml"
R="$(next_major_removals "$X" 11)"
assert_eq "next major: toolbar, gone in 12, on a Drupal 11 target" \
  "$(printf '%s' "$R" | jq -c '[.major, [.removals[] | [.name, .kind, .replacement_project, .files]]]')" '[12,[["toolbar","module","toolbar",["x.info.yml"]]]]'
assert_match "  as a report section" "$(next_major_section "$R")" '## What Drupal 12 will remove'
assert_match "  with its row" "$(next_major_section "$R")" '\| module `toolbar` \| 12\.0 \| .*project `toolbar`.* \| `x\.info\.yml` \|'
assert_eq "  the target that removes it: not the next major's" "$(next_major_removals "$X" 12)" ""
printf 'name: X\ntype: module\ncore_version_requirement: ^11.5\n' > "$X/x.info.yml"
assert_eq "  nothing removed: nothing, and no section" "$(next_major_removals "$X" 11)|$(next_major_section "")" "|"
printf 'name: X\ntype: theme\nbase theme: stable9\ncore_version_requirement: ^11.5\n' > "$X/x.info.yml"
assert_eq "  a removed base theme" "$(next_major_removals "$X" 11 | jq -c '[.removals[] | [.kind, .name]]')" '[["theme","stable9"]]'
printf '{"require": {"drupal/stable9": "^1"}}\n' > "$X/composer.json"
assert_eq "  composer.json already requires the contrib theme: nothing" "$(next_major_removals "$X" 11)" ""

t_done
