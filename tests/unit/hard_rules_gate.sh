#!/usr/bin/env bash
# The hard-rules gate (alias no-version-literals) and the scripts gate of
# scripts/dev/check.sh (T-M3-12, AR-22), on a scratch copy of the tree they
# read: green on HEAD, red on each injected fault (a hard-rule hit in a
# script, a template or a prompt; a new version literal in a script; a new
# script that skips an unknown flag, even one that later needs an argument,
# has no help or sources common.sh at the wrong depth or in a comment); a
# script's or a PHP template's comment line is not a hit, a prompt may quote an
# old three-major range, the H4 ratchet goes down only, a lock path spelled
# outside scripts/lib/lock.sh is a LOCK hit, and an allow-list row admits its
# rule for its path only.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
r="$T_TMP/tree"
mkdir -p "$r/tests/contract"
for d in scripts hooks templates commands skills agents config; do cp -R "$T_REPO/$d" "$r/"; done
cp "$T_REPO/tests/contract/hard-rules-allow.txt" "$r/tests/contract/"
# later GATE MESSAGE REGEX -> run GATE on a copy of the tree as it is now, in the
# background; `settle` then checks each "<status>|<number of findings>|<first
# finding>" in order. Each case costs seconds and none depends on another.
N=0; mkdir -p "$T_TMP/cases"
later() {
  local d="$T_TMP/cases/$N"
  mkdir -p "$d"; cp -R "$r" "$d/tree"; printf '%s' "$2" > "$d/msg"; printf '%s' "$3" > "$d/re"
  { "$T_SH" "$d/tree/scripts/dev/check.sh" --only "$1" --json 2> /dev/null \
      | jq -r '.gates[0] | "\(.status)|\(.findings | length)|\(.findings[0] // "")"' > "$d/got"; rm -rf "$d/tree"; } &
  t_slot
  N=$((N + 1))
}
settle() {
  local i=0
  wait
  while [[ "$i" -lt "$N" ]]; do
    assert_match "$(cat "$T_TMP/cases/$i/msg")" "$(cat "$T_TMP/cases/$i/got")" "$(cat "$T_TMP/cases/$i/re")"
    i=$((i + 1))
  done
}
later hard-rules "hard-rules: green on HEAD" '^pass\|0\|'
later no-version-literals "  the no-version-literals alias runs it" '^pass\|0\|'

# fault FILE LINE RULE -> the gate goes red with RULE first; FILE is restored.
fault() {
  local f="$r/$1"
  cp "$f" "$T_TMP/orig"
  printf '%s\n' "$2" >> "$f"
  later hard-rules "hard-rules: red on $3 in $1" "^fail\|1\|$3 $1"
  cp "$T_TMP/orig" "$f"
}
fault scripts/env/clean.sh '$rectorConfig->rule(SleepToSerializeRector::class);' H2
fault scripts/lib/toolchain.sh 'cfg="withComposerBased(drupal: true)"' H3
fault skills/minimal-port/SKILL.md 'Fetch https://www.drupal.org/project/foo/releases with WebFetch.' H5
fault scripts/analysis/deps-status.sh 'url="https://www.drupal.org/docs/upgrading-drupal"' H5
fault agents/drupal-viability-analyst.md 'Drupal 12 is stable, so target it.' H6
fault templates/rector.php.tmpl '  ->withSets([Drupal10SetList::DRUPAL_10])' AGG
fault scripts/env/ddev-up.sh 'ddev config --project-type=drupal12' DDEV
fault templates/rector.php.tmpl '  ->withRules([\\Rector\\Php85\\Rector\\Class_\\SleepToSerializeRector::class])' H2
fault templates/ddev-web-environment.yaml.tmpl 'DRUPILOT_RANGE: "^10 || ^11 || ^12"' H7
fault commands/drupilot-port.md 'Then run ddev drush migrate:import --all.' H9
fault scripts/lib/state.sh '_lock_of() { printf "%s" "$(project_state_path "$1")/drupilot-lock.json"; }' LOCK
fault commands/drupilot-status.md 'Read "$(project_state_path "$ROOT")/drupilot-lock.json".' LOCK
cp "$r/templates/rector.php.tmpl" "$T_TMP/orig"
printf ' * SleepToSerializeRector is skipped (a doc comment).\n// WakeupToUnserializeRector too.\n' >> "$r/templates/rector.php.tmpl"
later hard-rules "a PHP template's comment lines are not hits" '^pass\|0\|'
cp "$T_TMP/orig" "$r/templates/rector.php.tmpl"
cp "$r/commands/drupilot-port.md" "$T_TMP/orig"
printf 'A submodule left on `^8.8 || ^9 || ^10` is raised too.\n' >> "$r/commands/drupilot-port.md"
later hard-rules "H7: a prompt may quote an old three-major range" '^pass\|0\|'
cp "$T_TMP/orig" "$r/commands/drupilot-port.md"

cp "$r/scripts/env/clean.sh" "$T_TMP/orig"
printf '\n# a comment that names SleepToSerializeRector and drupal12\n' >> "$r/scripts/env/clean.sh"
later hard-rules "a script's comment line is not a hit" '^pass\|0\|'
printf 'x="^12"\n' >> "$r/scripts/env/clean.sh"
later hard-rules "H4: a new version literal in a script fails" '^fail\|1\|H4 scripts/env/clean.sh: '
printf 'H4 scripts/env/clean.sh 1  # test\n' >> "$r/tests/contract/hard-rules-allow.txt"
later hard-rules "  its allow-list count admits it" '^pass\|0\|'
cp "$T_TMP/orig" "$r/scripts/env/clean.sh"
later hard-rules "  removing it asks to lower the count (the ratchet only goes down)" '^fail\|1\|H4 scripts/env/clean.sh: 0 .*lower its count'
printf 'x="${h:0:12}"; [[ "$n" -ge 11 ]]\n' >> "$r/scripts/env/clean.sh"
later hard-rules "  a substring offset and a numeric test are not version literals" '^fail\|1\|H4 scripts/env/clean.sh: 0 '
cp "$T_TMP/orig" "$r/scripts/env/clean.sh"
sed '/^H4 scripts\/env\/clean.sh 1/d' "$r/tests/contract/hard-rules-allow.txt" > "$T_TMP/allow" && cat "$T_TMP/allow" > "$r/tests/contract/hard-rules-allow.txt"
printf '\nThe ddev config --project-type=drupal11 line.\n' >> "$r/commands/drupilot-status.md"
printf 'DDEV commands/drupilot-status.md  # test\n' >> "$r/tests/contract/hard-rules-allow.txt"
later hard-rules "an allow-list row admits its rule for its path" '^pass\|0\|'
printf '\nAnother ddev config --project-type=drupal11 line.\n' >> "$r/commands/drupilot-doctor.md"
later hard-rules "  and only for that path" '^fail\|1\|DDEV commands/drupilot-doctor.md'

later scripts "scripts: green on HEAD" '^pass\|0\|'
s="$r/scripts/env/zz-new.sh"
cat > "$s" <<'EOF'
#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/env/zz-new.sh
# A script the test adds.
#
# Usage:
#   zz-new.sh [--json]
# =============================================================================
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) print_usage "$0"; exit 0;;
    *) shift;;
  esac
done
EOF
chmod +x "$s"
later scripts "scripts: a new script that ignores an unknown flag fails" '^fail\|1\|scripts/env/zz-new.sh --drupilot-no-such-flag --help: exit 0, want 1'
sed_inplace() { local f="$1"; shift; sed "$@" "$f" > "$f.t" && cat "$f.t" > "$f" && rm -f "$f.t"; }
sed_inplace "$s" 's/    \*) shift;;/    *) echo "Unknown argument: $1" >\&2; exit 1;;/'
later scripts "  refusing it: green" '^pass\|0\|'
cp "$s" "$T_TMP/strict.sh"
sed_inplace "$s" 's/    \*) echo "Unknown argument: $1" >\&2; exit 1;;/    --subject) SUBJECT="${2:-}"; shift 2;;\n    *) echo "Unknown argument: $1" >\&2; shift;;/'
printf '[[ -n "${SUBJECT:-}" ]] || { echo "Missing --subject DIR" >&2; exit 1; }\n' >> "$s"
later scripts "  a lenient one that needs an argument still fails (no exit 1 at the flag)" '^fail\|1\|scripts/env/zz-new.sh --drupilot-no-such-flag --help: exit 0'
cp "$T_TMP/strict.sh" "$s"
sed_inplace "$s" 's#/\.\./lib/common\.sh#/lib/common.sh#'
later scripts "  common.sh at the wrong depth fails" '^fail\|.*zz-new.sh: does not source common.sh'
cp "$T_TMP/strict.sh" "$s"
sed_inplace "$s" 's#^\. "\$(dirname#\# . "$(dirname#'
later scripts "  a commented source line does not count" '^fail\|.*zz-new.sh: does not source common.sh'
settle
t_done
