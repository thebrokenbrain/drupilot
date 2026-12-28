#!/usr/bin/env bash
# git_stage_refs_prune (scripts/lib/git.sh): pipeline.sh keeps the stage
# checkpoints of the newest DRUPILOT_RUNS_KEEP runs only (the 1.3 site test: a
# site's repository collected three refs per module and run); the other refs
# of refs/drupilot/ are never touched, and a value that is not a positive
# integer keeps every run.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
R="$T_TMP/site"; mkdir -p "$R/web/modules/custom/m"
git -C "$R" init -q
git -C "$R" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init
H="$(git -C "$R" rev-parse HEAD)"
i=1
while [[ "$i" -le 12 ]]; do
  run="$(printf '20261215T1%02d000Z-abc%03d' "$i" "$i")"
  for s in upgrade php validate; do git -C "$R" update-ref "refs/drupilot/stages/$run/$s" "$H"; done
  i=$((i + 1))
done
git -C "$R" update-ref refs/drupilot/baseline "$H"
nref() { git -C "$R" for-each-ref --format='%(refname)' "$1" | grep -c . || true; }
assert_eq "a value that is not a positive integer keeps every run" "$(git_stage_refs_prune "$R/web/modules/custom/m" 0)|$(nref refs/drupilot/stages/)" "0|36"
assert_eq "keep 10: the two oldest runs' refs go" "$(git_stage_refs_prune "$R/web/modules/custom/m" 10)|$(nref refs/drupilot/stages/)" "6|30"
assert_eq "  the oldest run left is the third" "$(git -C "$R" for-each-ref --format='%(refname)' refs/drupilot/stages/ | sed -n '1p')" "refs/drupilot/stages/20261215T103000Z-abc003/php"
assert_eq "  the baseline ref stays" "$(nref refs/drupilot/baseline)" "1"
assert_eq "the default is DRUPILOT_RUNS_KEEP" "$(DRUPILOT_RUNS_KEEP=4 git_stage_refs_prune "$R")|$(nref refs/drupilot/stages/)" "18|12"
assert_eq "no repository: nothing" "$(git_stage_refs_prune "$T_TMP/nowhere" 1)" "0"
assert_eq "pipeline.sh prunes after its stages" "$(grep -c 'git_stage_refs_prune "\$SUBJECT"' "$T_REPO/scripts/ai/pipeline.sh")" "1"
t_done
