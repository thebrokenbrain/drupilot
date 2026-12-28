#!/usr/bin/env bash
# extract.sh copies another stage's reports instead of running the tools again
# when they were made from the same inputs (reused_from in the index), and runs
# them whenever something they depend on moved: the subject, composer.lock, the
# lock, .drupilot.json, the DDEV configuration, a tool config, a DRUPILOT_*
# setting, or another extension of the
# root (PHPStan reads its classes). A report that is no verdict (a crash, php
# -l without Docker, an unread release feed) is never copied; --fresh and
# DRUPILOT_DETERMINISTIC=false always run the tools. Stub tools, Docker-free.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
P="$T_TMP/plugin"; mkdir -p "$P/scripts/ai" "$P/scripts/analysis" "$P/scripts/php"
cp -R "$T_REPO/scripts/lib" "$P/scripts/"; cp -R "$T_REPO/config" "$P/"
cp "$T_REPO/scripts/ai/extract.sh" "$P/scripts/ai/"; cp "$T_REPO/scripts/php/"*.php "$P/scripts/php/"
R="$T_TMP/site"; S="$R/web/modules/custom/m"; N="$R/web/modules/custom/other"
mkdir -p "$R/web/core/lib" "$S/src" "$N/src"
printf '{"name":"x/site"}\n' > "$R/composer.json"; printf '{"packages":[]}\n' > "$R/composer.lock"
printf "<?php\nclass Drupal {\n  const VERSION = '11.4.8';\n}\n" > "$R/web/core/lib/Drupal.php"
printf 'name: M\ntype: module\ncore_version_requirement: ^11\n' > "$S/m.info.yml"
printf '<?php\n' > "$S/src/A.php"
printf 'name: O\ntype: module\ncore_version_requirement: ^11\n' > "$N/other.info.yml"
stub() { printf '#!/bin/sh\necho %s >> "%s/calls"\ncat "%s/out.%s"\nexit "$(cat "%s/rc.%s" 2>/dev/null || echo 0)"\n' "$1" "$T_TMP" "$T_TMP" "$1" "$T_TMP" "$1" > "$P/scripts/analysis/$1.sh"; }
for t in run-rector run-phpstan run-phpcs check-port-safety scan-signature-changes lint-extension-metadata php-target php-lint-window run-phpcompat scan-removals; do
  stub "$t"; printf '{"findings":[]}\n' > "$T_TMP/out.$t"
done
printf '{"status":"ok","file_diffs":[]}\n' > "$T_TMP/out.run-rector"
printf '{"files":{"web/modules/custom/m/src/A.php":{"messages":[{"line":1,"message":"x"}]}},"drupilot":{"status":"findings"}}\n' > "$T_TMP/out.run-phpstan"
printf '{"files":{}}\n' > "$T_TMP/out.run-phpcs"
printf '{"status":"pass","legs":[]}\n' > "$T_TMP/out.php-lint-window"
printf '{"status":"ok","findings":[]}\n' > "$T_TMP/out.run-phpcompat"
STUBS="$T_TMP/stubs"; mkdir -p "$STUBS"
printf '#!/bin/sh\njq -c "[.[] | . + {anchor: \\"A\\"}]"\n' > "$STUBS/php"; chmod +x "$STUBS/php"
RAW="$(project_state_path "$S")/raw"
# ex STAGE [ARG...] -> "<exit>|<tools run>|<reused_from>"
ex() {
  local st="$1"; shift; : > "$T_TMP/calls"
  t_run env CLAUDE_PLUGIN_ROOT="$P" PATH="$STUBS:$PATH" "$T_SH" "$P/scripts/ai/extract.sh" --subject "$S" --stage "$st" --json "$@"
  printf '%s|%s|%s' "$T_RC" "$(grep -c . "$T_TMP/calls" || true)" "$(jq -r .reused_from "$T_OUT")"
}
# Files are older than the index: -newer compares whole seconds on some systems.
find "$R" -exec touch -t 202601010000 {} +
RAN="0|10|null"; REUSED="0|0|08-php-index.json"

assert_eq "the first stage runs the ten tools" "$(ex php)" "$RAN"
assert_eq "the next stage on the same inputs copies them" "$(ex validate)" "$REUSED"
for t in rector phpstan php-lint removals anchors; do
  assert_file_eq "  $t: the same bytes" "$RAW/10-validate-$t.json" "$RAW/08-php-$t.json"
done
assert_eq "  the index names this stage's own files" \
  "$(jq -c '[.stage, .tools[0].file, (.tools | length)]' "$RAW/10-validate-index.json")" '["validate","10-validate-rector.json",10]'
assert_eq "--fresh runs them" "$(ex validate --fresh)" "$RAN"
assert_eq "DRUPILOT_DETERMINISTIC=false runs them" "$(DRUPILOT_DETERMINISTIC=false ex validate)" "$RAN"
assert_eq "a stage run again copies from the later one too" "$(ex validate)|$(ex php)" "$REUSED|0|0|10-validate-index.json"

# Each input that moves.
moved() {  # moved MESSAGE: validate must run; then php again, for the next case
  assert_eq "$1: the tools run" "$(ex validate)" "$RAN"
  ex php > /dev/null
}
printf '<?php\n// Changed.\n' > "$S/src/A.php"; moved "the subject changed"
printf '{"packages":[1]}\n' > "$R/composer.lock"; moved "composer.lock changed"
printf '<?php // config\n' > "$R/rector.php"; moved "a root tool config changed"
DRUPILOT_PROJECT_DIR="$R" lock_set_json .replacements '{"contact":{}}' > /dev/null; moved "the lock changed"
printf '{"DRUPILOT_PHPSTAN_LEVEL": "5"}\n' > "$R/.drupilot.json"; moved "a setting in .drupilot.json changed"
mkdir -p "$R/.ddev"; printf 'php_version: "8.4"\n' > "$R/.ddev/config.yaml"; moved "the DDEV configuration changed"
printf '<ruleset name="x"/>\n' > "$T_TMP/rules.xml"; export DRUPILOT_PHPCS_RULESET="$T_TMP/rules.xml"; ex php > /dev/null
printf '<ruleset name="y"/>\n' > "$T_TMP/rules.xml"; moved "the ruleset DRUPILOT_PHPCS_RULESET names changed"
unset DRUPILOT_PHPCS_RULESET; ex php > /dev/null
assert_eq "a DRUPILOT_* setting changed: the tools run" "$(DRUPILOT_PHPSTAN_LEVEL=5 ex validate)" "$RAN"
touch -t 203001010000 "$N/other.info.yml"
assert_eq "another extension of the root changed: the tools run" "$(ex validate)" "$RAN"
touch -t 202601010000 "$N/other.info.yml"
assert_eq "  and nothing moved: copied again" "$(ex validate)" "$REUSED"

# A report that is no verdict is never copied.
noverdict() {  # noverdict MESSAGE TOOL REPORT [RC]
  local keep; keep="$(cat "$T_TMP/out.$2")"
  printf '%s\n' "$3" > "$T_TMP/out.$2"; [[ -z "${4:-}" ]] || printf '%s' "$4" > "$T_TMP/rc.$2"
  ex php --fresh > /dev/null; rm -f "$RAW"/10-validate-*.json
  printf '%s\n' "$keep" > "$T_TMP/out.$2"; rm -f "$T_TMP/rc.$2"
  assert_eq "$1: the next stage runs the tools" "$(ex validate)" "$RAN"
}
noverdict "Rector crashed" run-rector '{"status":"error","file_diffs":[]}'
noverdict "Rector exit 3" run-rector '{"status":"ok","file_diffs":[]}' 3
noverdict "PHPStan crashed" run-phpstan '{"files":{},"drupilot":{"status":"crashed"}}'
noverdict "php -l without Docker" php-lint-window '{"status":"skipped","legs":[]}'
noverdict "PHPCompatibility degraded" run-phpcompat '{"status":"degraded","findings":[]}'
noverdict "the release feed was not read" scan-removals '{"findings":[{"action":"verify","name":"contact"}]}'
t_done
