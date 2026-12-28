#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/ai/manifest.sh
# The port manifest, generated (T-M4-10, AR-10, 01-R9, ADR 0027): what a port
# or a refactor did, as port-manifest.json (schema 1) in the subject's hidden
# state dir. It is built from what the scripts recorded, never from memory:
#   findings.json      the last extraction: deprecations_remaining (the
#                      current hard and unknown PHPStan occurrences, and
#                      those of the scan for the deprecations PHPStan cannot
#                      see: runtime-deprecation:<id>),
#                      deferred_to_phase2 (the next-major symbols), and the
#                      stage's raw reports: port_safety, signature_changes,
#                      metadata_lint (the scripts' --json, canonical) and
#                      soft_deprecations (classify-deprecations.sh --json on
#                      the raw PHPStan report)
#   worklist.json      the lane x status table and every item
#   the stage's php-target, php-lint and phpcompat raw reports: php_window
#                      (the window, the php -l legs, the compile-time
#                      deprecations, how PHPCompatibility ran and what it
#                      found, and the human items of the PHP window with
#                      their findings)
#   actions.jsonl      the codemods applied and still in effect
#   rector-rules.json  the rules and files of the applying Rector run, and
#                      attributes-rules.json those of the attribute pass
#                      (convert-attributes.sh --apply)
#   digests verdicts   digests-decisions.json: the rules rejected
#   decision log       log-decision.sh: the count per kind (port-report.sh
#                      merges the entries themselves)
#   the git diff       against the port's base (git_port_base_ref, the base
#                      make-patch.sh --local uses): files_changed, files, and
#                      manual_edits (the files neither Rector nor a codemod
#                      changed)
#   info.yml, composer.json, assess.json, core-matrix.json: the requirement,
#                      require.php, the SemVer bump (the assessment's for a
#                      port whose final requirement is the one it
#                      recommended, else core_version_bump from the
#                      requirement before the port, null when that is
#                      unknown; a refactor is a major), d10_support.
# The model writes only the rationale: --rationale FILE, a JSON object
# {"<key>": "why"}, the key an item id of the worklist, the id of an item an
# earlier worklist had and the port resolved (worklist-resolved.json, which
# classify.sh keeps: the model writes the rationale against the worklist it
# saw, and the next extraction drops the items it fixed), or the path of a
# file the port changed, relative to the subject: the why of a manual edit
# (manual_edits[].why), or of a file a tool changed too (port-report.sh
# shows it under "Also explained"); with no git history, any file of the
# subject. An item id no worklist of the port lists any more (fixed by hand,
# then the pipeline run again from upgrade) is kept with a warning when the
# subject's decision log names it; any other key is refused. A previous manifest's rationale is kept
# for the keys still valid, except an item it listed as resolved that is
# open again (a revert); each named file keeps the hash it had when its why
# was given (rationale_hashes), and rationale_stale lists the files changed
# since, whose why the report shows as given before the change.
# The same inputs give the same document outside meta; inputs records the
# hashes it was built from. port-report.sh renders it.
#
# Usage:
#   manifest.sh --subject DIR [--phase port|refactor] [--rationale FILE]
#               [--base REF] [--no-write] [--json] [-h|--help]
#     --subject DIR      the module/theme
#     --phase P          port (default) or refactor
#     --rationale FILE   {item id or changed file: text}, the model's only
#                        input
#     --base REF         the port's git base (default: git_port_base_ref)
#     --no-write         do not write port-manifest.json (with --json: a dry
#                        run)
#     --json             print the manifest on STDOUT
#
# Exit codes: 0 done · 1 usage error, no findings.json or worklist.json for
# the subject (run the pipeline first), or a rationale key that is neither an
# item of the worklist, one it resolved, nor a file the port changed · 2 jq
# missing.
# =============================================================================
set -euo pipefail
# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

SUBJECT=""; PHASE="port"; RATIONALE=""; BASE=""; WRITE=1; AS_JSON=0
usage() { print_usage "${BASH_SOURCE[0]}"; }
while [[ $# -gt 0 ]]; do
  case "$1" in
    --subject) SUBJECT="${2:-}"; shift 2 || die "--subject needs a value" 1;;
    --phase) PHASE="${2:-}"; shift 2 || die "--phase needs a value" 1;;
    --rationale) RATIONALE="${2:-}"; shift 2 || die "--rationale needs a value" 1;;
    --base) BASE="${2:-}"; shift 2 || die "--base needs a value" 1;;
    --no-write) WRITE=0; shift;;
    --json) AS_JSON=1; shift;;
    -h|--help) usage; exit 0;;
    *) die "Unknown argument: $1 (see --help)" 1;;
  esac
done
[[ -n "$SUBJECT" && -d "$SUBJECT" ]] || die "Pass --subject DIR (an existing directory)." 1
case "$PHASE" in port|refactor) ;; *) die "--phase is port or refactor." 1;; esac
have_cmd jq || die "jq is required (run /drupilot-doctor)." 2
SUBJECT="$(cd "$SUBJECT" && pwd)"
usage_mark "$SUBJECT"   # port-cost.sh
SD="$(project_state_path "$SUBJECT")"
F="$SD/findings.json"; W="$(worklist_file "$SUBJECT")"
jq -e '.schema == 1 and (.findings | type) == "array"' "$F" > /dev/null 2>&1 || die "No findings.json for $SUBJECT: run the pipeline first." 1
jq -e '.schema == 1 and (.items | type) == "array"' "$W" > /dev/null 2>&1 || die "No worklist.json for $SUBJECT: run the pipeline first." 1
if [[ -n "$RATIONALE" && ! -f "$RATIONALE" ]]; then
  log_warn "$RATIONALE does not exist: no rationale given this time (an earlier one is kept)."
  RATIONALE=""
fi
if [[ -n "$RATIONALE" ]]; then
  jq -e 'type == "object" and all(.[]; type == "string")' "$RATIONALE" > /dev/null 2>&1 \
    || die "$RATIONALE is not a JSON object of item id (or changed file) -> text." 1
fi
MN="$(subject_machine_name "$SUBJECT" 2> /dev/null || basename "$SUBJECT")"
TYPE="$(subject_type "$SUBJECT" 2> /dev/null || echo module)"
ROOT="$(find_drupal_root "$SUBJECT" 2> /dev/null || true)"
if [[ -n "$ROOT" && -z "${DRUPILOT_PROJECT_DIR:-}" ]]; then export DRUPILOT_PROJECT_DIR="$ROOT"; fi
TMP="$(mktemp -d "${TMPDIR:-/tmp}/drupilot-manifest.XXXXXX")"
trap 'rm -rf "$TMP" 2> /dev/null || true' EXIT
json_or() {  # json_or FILE DEFAULT -> FILE when it holds one JSON value, else a file holding DEFAULT
  if [[ -f "$1" ]] && jq -e -s 'length == 1' "$1" > /dev/null 2>&1; then printf '%s' "$1"
  else printf '%s\n' "$2" > "$TMP/d.$(printf '%s' "$1" | cksum | cut -d' ' -f1)"; printf '%s' "$TMP/d.$(printf '%s' "$1" | cksum | cut -d' ' -f1)"; fi
}

# The raw reports of the stage findings.json was extracted at. They must be
# of the tree as it is: an extraction of other sources (the assess stage's,
# before the port) would report the module as it was.
STAGE="$(jq -r '.stage // ""' "$F")"
IDX="$(find "$SD/raw" -name "[0-9][0-9]-$STAGE-index.json" 2> /dev/null | LC_ALL=C sort | sed -n '$p' || true)"
XD="$(jq -r '.subject_digest // empty' "$IDX" 2> /dev/null || true)"
if [[ -n "$XD" && "$XD" != "$(subject_digest "$SUBJECT")" ]]; then
  die "findings.json is of other sources than the module now (stage $STAGE): extract on the ported tree first (fixpoint.sh, or extract.sh --stage validate, normalize-findings.sh --stage validate and classify.sh)." 1
fi
[[ -n "$XD" ]] || log_warn "The $STAGE extraction does not record the sources it saw: its reports are taken as the module's now."
raw() {  # raw TOOL -> the stage's raw report of TOOL without meta, or null (none, or the tool printed no report)
  local r
  r="$(find "$SD/raw" -name "[0-9][0-9]-$STAGE-$1.json" 2> /dev/null | LC_ALL=C sort | sed -n '$p' || true)"
  if [[ -n "$r" ]] && jq -e 'type == "object" and ((has("error") and has("exit_code")
       and ((has("findings") or has("files") or has("file_diffs")) | not)) | not)' "$r" > /dev/null 2>&1; then
    jq -c 'del(.meta)' "$r"
  else
    printf 'null'
  fi
  return 0
}
raw port-safety > "$TMP/ps.json"; raw signatures > "$TMP/sig.json"; raw metadata > "$TMP/meta.json"
raw php-target > "$TMP/phpt.json"; raw php-lint > "$TMP/lint.json"; raw phpcompat > "$TMP/pc.json"
REQ="$(sed -n 's/^core_version_requirement[[:space:]]*:[[:space:]]*//p' "$SUBJECT/$MN.info.yml" 2> /dev/null | sed -n '1p' | tr -d "'\"" | sed 's/[[:space:]]*#.*$//; s/[[:space:]]*$//' || true)"
TMAJ="$(jq -r '.target.major // empty' "$F")"; [[ -n "$TMAJ" ]] || TMAJ="$(resolve_target_major)"
POLICY="$(jq -r '.target.soft_policy // empty' "$F")"; [[ -n "$POLICY" ]] || POLICY="$(config_get DRUPILOT_SOFT_DEPRECATIONS report)"
printf 'null\n' > "$TMP/soft.json"
_rp="$(find "$SD/raw" -name "[0-9][0-9]-$STAGE-phpstan.json" 2> /dev/null | LC_ALL=C sort | sed -n '$p' || true)"
if [[ -n "$_rp" ]]; then
  bash "$(plugin_root)/scripts/analysis/classify-deprecations.sh" --file "$_rp" --subject "$SUBJECT" --target-major "$TMAJ" \
    --policy "$POLICY" --phase "$PHASE" --json < /dev/null > "$TMP/soft.raw" 2> /dev/null || true
  [[ -s "$TMP/soft.raw" ]] && jq -e 'type == "object"' "$TMP/soft.raw" > /dev/null 2>&1 && jq -c 'del(.meta)' "$TMP/soft.raw" > "$TMP/soft.json"
fi

# d10_support: the core matrix when it is fresh, else declared or n/a.
D10="n/a"
if constraint_admits_major "$REQ" "$((TMAJ - 1))"; then D10="declared-not-verified"; fi
CM="$SD/core-matrix.json"
if [[ -f "$CM" ]] && [[ "$(jq -r '.subject_digest // ""' "$CM" 2> /dev/null)" == "$(subject_digest "$SUBJECT")" ]]; then
  _v="$(jq -r '.d10_support // empty' "$CM" 2> /dev/null || true)"; [[ -z "$_v" ]] || D10="$_v"
fi

# The git diff against the port's base, relative to the subject.
: > "$TMP/files.tsv"; BASE_SHA=""
if git -C "$SUBJECT" rev-parse --git-dir > /dev/null 2>&1; then
  REF="$(git_port_base_ref "$SUBJECT" "$BASE" 2> /dev/null || true)"
  [[ -n "$REF" ]] || die "The base '$BASE' does not exist in $SUBJECT's repository." 1
  BASE_SHA="$(git -C "$SUBJECT" rev-parse --verify --quiet "$REF^{commit}" 2> /dev/null || true)"
  # The paths make-patch.sh --local leaves out: drupilot's own files, the
  # patches, and the local-environment residue.
  set -- . ':(exclude).drupilot' ':(exclude).drupilot.json' ':(exclude)drupilot-lock.json' ':(exclude).ddev' \
    ':(exclude)vendor' ':(exclude).phpstan-cache' ':(exclude,glob)**/node_modules/**' ':(exclude,glob)**/*.patch' \
    ':(exclude,glob)**/*.orig' ':(exclude,glob)**/*.rej'
  {
    git -C "$SUBJECT" -c core.quotepath=false diff --relative --no-renames --name-status "$REF" -- "$@" 2> /dev/null || true
    git -C "$SUBJECT" -c core.quotepath=false ls-files --others --exclude-standard -- "$@" 2> /dev/null | sed 's/^/A\t/' || true
  } | awk -F'\t' 'NF >= 2 { print substr($1, 1, 1) "\t" $2 }' | LC_ALL=C sort -u -t "$(printf '\t')" -k2,2 > "$TMP/files.tsv" || true
fi
# An info.yml whose only change is its core_version_requirement line is what
# set-core-requirement.sh writes: with no rationale for it, the manual edit
# says so (the second site test listed it with no reason).
printf '[]\n' > "$TMP/toolinfo.json"
if [[ -n "$BASE_SHA" ]]; then
  awk -F'\t' '$1 == "M" && $2 ~ /\.info\.yml$/ { print $2 }' "$TMP/files.tsv" | while IFS= read -r _f; do
    _ch="$(git -C "$SUBJECT" diff -U0 --relative "$REF" -- "$_f" 2> /dev/null | grep -E '^[+-]' | grep -v -E '^(\+\+\+|---) ' || true)"
    [[ -n "$_ch" ]] || continue
    printf '%s\n' "$_ch" | grep_q -v -E '^[+-][[:space:]]*core_version_requirement:' || printf '%s\n' "$_f"
  done | jq -R . | jq -s -c . > "$TMP/toolinfo.json" 2> /dev/null || printf '[]\n' > "$TMP/toolinfo.json"
fi
PATCH=""; _pn="$MN-$(target_patch_desc "$TMAJ").patch"; [[ -f "$SUBJECT/$_pn" ]] && PATCH="$_pn"

# The rationale given now and the previous manifest's (with the items it
# listed as resolved and the hash each explained file had), each through a
# file: one argv string is capped.
printf '{}\n' > "$TMP/ratprev.json"; printf '[]\n' > "$TMP/prevres.json"; printf '{}\n' > "$TMP/prevhash.json"
if [[ -f "$SD/port-manifest.json" ]]; then
  jq -c '(.rationale // {}) | if type == "object" then . else {} end' "$SD/port-manifest.json" > "$TMP/ratprev.json" 2> /dev/null \
    || printf '{}\n' > "$TMP/ratprev.json"
  jq -c '[((.worklist // {}).resolved // [])[]? | .id? // empty]' "$SD/port-manifest.json" > "$TMP/prevres.json" 2> /dev/null \
    || printf '[]\n' > "$TMP/prevres.json"
  jq -c '(.rationale_hashes // {}) | if type == "object" then . else {} end' "$SD/port-manifest.json" > "$TMP/prevhash.json" 2> /dev/null \
    || printf '{}\n' > "$TMP/prevhash.json"
fi
printf '{}\n' > "$TMP/ratnew.json"; [[ -z "$RATIONALE" ]] || jq -c . "$RATIONALE" > "$TMP/ratnew.json"
# The hash of each file a rationale key names (a key that is not an item id).
: > "$TMP/hash.tsv"
jq -r -s '(.[0] + .[1]) | keys[] | select(test("^W-[0-9a-f]+$") | not)' "$TMP/ratprev.json" "$TMP/ratnew.json" 2> /dev/null \
  | while IFS= read -r _k; do
      case "$_k" in /*|*..*) continue;; esac
      if [[ -f "$SUBJECT/$_k" ]]; then printf '%s\t%s\n' "$_k" "$(file_hash "$SUBJECT/$_k")" >> "$TMP/hash.tsv"; fi
    done
jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | {key: .[0], value: .[1]}) | from_entries' "$TMP/hash.tsv" > "$TMP/curhash.json"
# The keys a rationale may name: the worklist's items, the items the port
# resolved (worklist-resolved.json) and the files it changed; with no git
# history there is no diff to tell those files, so any file of the module.
RES="$(worklist_resolved_file "$SUBJECT")"
jq -e '.schema == 1 and (.items | type) == "array"' "$RES" > /dev/null 2>&1 || RES="$(json_or "" '{"schema": 1, "items": []}')"
jq -n -c --slurpfile w "$W" --slurpfile r "$RES" --rawfile files "$TMP/files.tsv" --slurpfile ch "$TMP/curhash.json" \
  --arg git "$([[ -n "$BASE_SHA" ]] && echo 1 || echo 0)" '
  [($w[0].items // [])[].id, ($r[0].items // [])[].id,
   ($files | split("\n")[] | select(length > 0) | split("\t") | .[1] | select(. != null)),
   (if $git == "0" then ($ch[0] | keys[]) else empty end)] | unique' > "$TMP/keys.json"
if [[ -n "$RATIONALE" ]]; then
  # An item id the port's worklists no longer know (fixed by hand, then the
  # pipeline run again from its upgrade stage, which starts the resolved
  # record afresh: the second site test) is kept, with a warning, when this
  # subject's decision log names it; any other unknown key is refused.
  DLOG="$(decisions_log_file "$SUBJECT")"
  LOST=""
  if [[ -f "$DLOG" ]]; then
    LOST="$(jq -r --slurpfile k "$TMP/keys.json" --rawfile dl "$DLOG" --arg s "$SUBJECT" '
      ([$dl | split("\n")[] | select(length > 0) | (try fromjson catch null) | select(type == "object" and .subject == $s) | tostring] | join("\n")) as $mine
      | [keys[] | select(test("^W-[0-9a-f]+$") and (. as $x | $k[0] | index($x) | not) and (. as $x | $mine | contains($x)))] | join(", ")' "$RATIONALE")"
  fi
  if [[ -n "$LOST" ]]; then
    log_warn "Kept the rationale of $LOST, which no worklist of this port lists any more (an item fixed by hand before the pipeline ran again from its upgrade stage)."
    jq -c --arg l "$LOST" '. + ($l | split(", "))' "$TMP/keys.json" > "$TMP/keys2.json" && mv -f "$TMP/keys2.json" "$TMP/keys.json"
  fi
  BAD="$(jq -r --slurpfile k "$TMP/keys.json" '[keys[] | select(. as $x | $k[0] | index($x) | not)] | join(", ")' "$RATIONALE")"
  if [[ -n "$BAD" && -z "$BASE_SHA" ]]; then
    die "Not an item of the worklist, one the port resolved (worklist-resolved.json) or a file of the module (no git history to tell which files the port changed): $BAD." 1
  fi
  [[ -z "$BAD" ]] || die "Not an item of the worklist, one the port resolved (worklist-resolved.json) or a file it changed: $BAD." 1
fi

# The other inputs, each read defensively.
RR="$(json_or "$(rector_rules_file "$SUBJECT")" '{}')"
AT="$(json_or "$SD/attributes-rules.json" '{}')"
DD="$(json_or "$(digests_decisions_file "$SUBJECT")" '{"decisions": []}')"
AS="$(json_or "$SD/assess.json" '{}')"
actions_state "$SD/actions.jsonl" "$SUBJECT" "$TMP/acts.json" || printf '{"last": {}, "effective": {}, "now": {}, "files": true}\n' > "$TMP/acts.json"
decisions_for_subject "$SUBJECT" > "$TMP/dec.json"
COMPOSER_PHP="$(jq -r '.require.php // empty' "$SUBJECT/composer.json" 2> /dev/null || true)"
SUBREL="$(jq -r '.subject.path // ""' "$F")"
# The SemVer bump of the final requirement (core_version_bump): from the one
# the module declared before the port, a refactor being a BC break. That
# requirement comes from the assessment (assess.json, else the provisional
# one), else from the info.yml at the port's base; when none of them can be
# read it is unknown and so is a port's bump (null; a refactor is still a
# major). The assessment's own bump,
# computed for the port phase, is kept for a port whose final requirement is
# the one it recommended.
VBUMP=""
if [[ -n "$REQ" ]]; then
  _known=0; _cur=""
  for _af in "$SD/assess.json" "$SD/assess-provisional.json"; do
    if jq -e 'type == "object" and has("current_core_version_requirement")' "$_af" > /dev/null 2>&1; then
      _cur="$(jq -r '.current_core_version_requirement // empty' "$_af" 2> /dev/null || true)"; _known=1; break
    fi
  done
  if [[ "$_known" == "0" && -n "$BASE_SHA" ]] && git -C "$SUBJECT" cat-file -e "$BASE_SHA:./$MN.info.yml" 2> /dev/null; then
    _cur="$(git -C "$SUBJECT" show "$BASE_SHA:./$MN.info.yml" 2> /dev/null \
      | sed -n 's/^core_version_requirement[[:space:]]*:[[:space:]]*//p' | sed -n '1p' | tr -d "'\"" \
      | sed 's/[[:space:]]*#.*$//; s/[[:space:]]*$//' || true)"
    _known=1
  fi
  # A refactor is a major whatever the requirement before it.
  if [[ "$_known" == "1" || "$PHASE" == "refactor" ]]; then
    VBUMP="$(core_version_bump "$_cur" "$REQ" "$([[ "$PHASE" == "refactor" ]] && echo true || echo false)" "$TMAJ")"
  fi
fi

# The actions log's hash, without each record's time ("at"): the same
# actions give the same hash on every run.
ACTH=""
if [[ -s "$SD/actions.jsonl" ]]; then
  ACTH="$(jq -R -c 'fromjson? // empty | del(.at)' "$SD/actions.jsonl" 2> /dev/null | json_hash || true)"
fi
DOC="$TMP/manifest.json"
jq -n -c --slurpfile f "$F" --slurpfile w "$W" --slurpfile rr "$RR" --slurpfile at "$AT" --slurpfile dd "$DD" --slurpfile asj "$AS" \
  --slurpfile acts "$TMP/acts.json" --slurpfile dec "$TMP/dec.json" --slurpfile ps "$TMP/ps.json" --slurpfile sig "$TMP/sig.json" \
  --slurpfile md "$TMP/meta.json" --slurpfile soft "$TMP/soft.json" --rawfile files "$TMP/files.tsv" --slurpfile toolinfo "$TMP/toolinfo.json" \
  --slurpfile phpt "$TMP/phpt.json" --slurpfile lint "$TMP/lint.json" --slurpfile pc "$TMP/pc.json" --arg phpre "$PHP_WINDOW_REASONS_ERE" \
  --slurpfile res "$RES" --slurpfile keys "$TMP/keys.json" \
  --slurpfile ratprev "$TMP/ratprev.json" --slurpfile ratnew "$TMP/ratnew.json" --slurpfile prevres "$TMP/prevres.json" \
  --slurpfile prevhash "$TMP/prevhash.json" --slurpfile curhash "$TMP/curhash.json" --arg phase "$PHASE" --arg mn "$MN" --arg type "$TYPE" \
  --arg req "$REQ" --arg rphp "$COMPOSER_PHP" --arg pt "$(resolve_php_target)" --arg d10 "$D10" --arg patch "$PATCH" \
  --arg base "$BASE_SHA" --arg subrel "$SUBREL" --arg acth "$ACTH" --arg vbump "$VBUMP" '
  $f[0] as $F | $w[0] as $W | $rr[0] as $RR | $asj[0] as $A | $acts[0] as $ST
  | def occ: ([(.sources // [])[] | select(.tool == "phpstan" or ((.rule // "") | startswith("runtime-deprecation:")))] | length) as $n | if $n > 0 then $n else 1 end;
    def nz: if . == "" then null else . end;
    ($files | split("\n") | map(select(length > 0) | split("\t") | {status: .[0], path: .[1]})) as $diff
  # The files of the Rector run and of the attribute pass, relative to the
  # subject (they name them from the root).
  | ((($RR.files // []) + ($at[0].files // [])) | map(if $subrel != "" and startswith($subrel + "/") then .[($subrel | length) + 1:] else . end)) as $rfiles
  # A Rector record without its files (drupilot 0.9) cannot tell manual edits apart.
  | (($RR | length) > 0 and ($RR | has("files") | not)) as $rfunknown
  # The codemods in effect: the last applied action of each, while its file
  # still holds its output.
  | ([$ST.last[] | select(.status == "applied" and (.file | type) == "string"
        and ($ST.now[.file] // null) == ($ST.effective[.file] // "") )]
     | map({recipe, version, file, finding_id}) | sort_by([.file, .recipe, .finding_id])) as $codemods
  | ($codemods | map(.file) | unique) as $cfiles
  | ([$W.items[] | {lane, status}] | group_by(.lane) | map({key: .[0].lane, value: (group_by(.status) | map({key: .[0].status, value: length}) | from_entries)}) | from_entries) as $ls
  # The previous rationale is kept for the keys still valid, except the why
  # of an item the previous manifest listed as resolved that is open again
  # (a revert). A file keeps the hash it had when its why was given, so a
  # why given before the file last changed is flagged (rationale_stale).
  | def ispath: test("^W-[0-9a-f]+$") | not;
    ([$W.items[].id]) as $wids
  | (($ratprev[0] | with_entries(select(.key as $k
        | ($keys[0] | index($k)) != null
          and (($k | ispath) or ($prevres[0] | index($k)) == null or ($wids | index($k)) == null))))
     + $ratnew[0]) as $rat
  | ([$rat | keys[] | select(ispath) | . as $p
      | {key: $p, value: (if ($ratnew[0] | has($p)) then ($curhash[0][$p] // null) else ($prevhash[0][$p] // $curhash[0][$p] // null) end)}
      | select(.value != null)] | from_entries) as $rhash
  # The resolved items the rationale names (the ones no longer in the worklist).
  | ([($res[0].items // [])[] | select(.id as $i | ($rat | has($i)) and ([$W.items[].id] | index($i) | not))
      | {id, lane, file, anchor, rationale: $rat[.id]}] | sort_by(.id)) as $resolved
  # The latest verdict of each digests rule for the digests commit: a rule
  # applied, then rejected and reverted (training run 03) is rejected only.
  | ([($dd[0].decisions // [])[] | select($RR.digests_sha == null or .digests_sha == $RR.digests_sha)]
     | group_by(.rule) | map(max_by(.at // ""))) as $dlast
  | ([$dlast[] | select(.verdict == "reject") | {rule, by: (.by // "developer"), why: (.reason // null)}]) as $drej
  | ([$drej[].rule]) as $drejr
  | {schema: 1, tool: "manifest", phase: $phase, machine_name: $mn, type: $type, subject: (if $subrel == "" then null else $subrel end),
     core_version_requirement: ($req | nz), require_php: ($rphp | nz), php_target: $pt,
     version_bump: (if $phase == "port" and ($A.recommended_core_version_requirement // null) == $req then ($A.version_bump // null) else ($vbump | nz) end),
     d10_support: $d10,
     rector_official_files: (if ($RR.official_files | type) == "array" then ($RR.official_files | length) else ($RR.changed_files // null) end),
     rector_rules: (if ($RR.rule_hits // null) == null and ($at[0].rule_hits // null) == null then null
                    else ($RR.rule_hits // {}) + ($at[0].rule_hits // {}) end),
     digests: {applied: (($RR.rule_hits.digests // {}) | keys | map(select(. as $r | $drejr | index($r) | not))), rejected: [$drej[] | {rule: .rule, reason: (if .why != null then .why elif .by == "auto" then "rejected by an autonomous run (its safe default)" else "rejected by the developer" end)}],
               skipped: (($RR.digests_ran // false) != true and (($RR.rule_hits.digests // {}) | length) == 0 and ($drej | length) == 0)},
     codemods: $codemods,
     manual_edits: (if $base == "" or $rfunknown then null
                    else [$diff[] | select(.path as $p | ($rfiles | index($p) | not) and ($cfiles | index($p) | not)) | {edit: .path, why: ($rat[.path] // (if (.path as $p | $toolinfo[0] | index($p)) then "Its core_version_requirement only, which set-core-requirement.sh sets to the port\u0027s range." else null end)), change_record: null}] end),
     # (An object value with a binary operator is wrapped whole: jq 1.6.)
     worklist: ({by_lane_status: $ls,
                 items: [$W.items[] | {id, lane, status, file, anchor, blocking, recipes: (.recipes // []), findings: (.finding_ids | length)}
                         + (if $rat[.id] then {rationale: $rat[.id]} else {} end)]}
                + (if ($resolved | length) > 0 then {resolved: $resolved} else {} end)),
     rationale: $rat,
     # The hash each explained file had when its why was given, and the
     # files changed since (their why is shown as given before the change).
     rationale_hashes: ($rhash | if length > 0 then . else null end),
     rationale_stale: ([$rhash | to_entries[] | select(($curhash[0][.key] // null) != .value) | .key] | if length > 0 then . else null end),
     # The PHP window: the php -l legs and the human items of its constructs.
     php_window: (if $phpt[0] == null and $lint[0] == null and $pc[0] == null then null
                  else {floor: ($phpt[0].floor // null), target: ($phpt[0].target // null),
                        window: ($lint[0].window // null),
                        unsearched: ($phpt[0].unsearched // []),
                        lint: (if $lint[0] == null then null
                               else {status: $lint[0].status,
                                     legs: [($lint[0].legs // [])[] | {php, status, errors, deprecations}],
                                     deprecations: ([($lint[0].legs // [])[] | .php as $v | (.messages // [])[]
                                                     | select(.kind == "deprecated") | {php: $v, file, line, message}]
                                                    | sort_by([.file, (.line // 0), .php]))} end),
                        # PHPCompatibility: how it ran (an alpha, ADR 0003) and what it found.
                        phpcompat: (if ($pc[0] | type) != "object" or ($pc[0].tool // "") != "phpcompat" then null
                                    else {status: $pc[0].status, reason: ($pc[0].reason // null),
                                          test_version: ($pc[0].test_version // null), standards: ($pc[0].standards // []),
                                          version: (($pc[0].versions // {})["phpcompatibility/php-compatibility"] // null),
                                          alpha: ($pc[0].alpha // false),
                                          # The findings the stage kept (a Syntax false positive dropped), and
                                          # the ones a catalog row covers.
                                          counts: (if $pc[0].status != "ok" then null
                                                   else ([$F.findings[] | select(.tool == "phpcompat") | .rule | capture("^php-compat-(?<k>[a-z]+):").k] as $ks
                                                         | {floor: ([$ks[] | select(. == "floor")] | length),
                                                            removed: ([$ks[] | select(. == "removed")] | length),
                                                            deprecated: ([$ks[] | select(. == "deprecated")] | length),
                                                            covered: (($pc[0].counts // {}).covered // 0)}) end),
                                          fallback_floor: (($pc[0].fallback // {}) | .floor // null)} end),
                        items: [$W.items[] | select(.lane == "human" and ((.reason // "") | test($phpre)))
                                | . as $i
                                | {id, file, anchor, status, blocking, reason,
                                   findings: [$F.findings[] | select(.id as $x | $i.finding_ids | index($x)) | {rule, line, message}]}]} end),
     deprecations_remaining: ([$F.findings[] | select(.scope == "current" and (.tool == "phpstan" or ((.rule // "") | startswith("runtime-deprecation:"))) and (.class == "hard" or .class == "unknown")) | occ] | add // 0),
     deferred_to_phase2: ([$F.findings[] | select(.scope == "next-major") | (.symbol // empty)] | unique),
     files_changed: (if $base == "" then null else ($diff | length) end),
     files: $diff,
     patch: ($patch | nz),
     port_safety: $ps[0], signature_changes: $sig[0], metadata_lint: $md[0], soft_deprecations: $soft[0],
     decisions: {count: ($dec[0] | length), by_kind: ($dec[0] | group_by(.kind // "?") | map({key: (.[0].kind // "?"), value: length}) | from_entries)},
     inputs: {findings_hash: ($F.meta.findings_hash // null), findings_stage: ($F.stage // null), worklist_hash: ($W.meta.worklist_hash // null),
              actions_hash: ($acth | nz), base: ($base | nz)}}
  | with_entries(select(.value != null or (.key | IN("core_version_requirement", "require_php", "version_bump", "rector_official_files", "rector_rules", "files_changed", "patch", "subject", "manual_edits"))))' \
  | canon_json > "$DOC"
jq -e '.schema == 1' "$DOC" > /dev/null 2>&1 || die "Could not build the manifest." 1
jq --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg v "$(plugin_version 2> /dev/null || true)" \
  '. + {meta: {generated_at: $at, drupilot_version: (if $v == "" then null else $v end)}}' "$DOC" | canon_json > "$DOC.meta"
if [[ "$WRITE" == "1" ]]; then
  mkdir -p "$SD" 2> /dev/null || die "Cannot create $SD." 1
  cp "$DOC.meta" "$SD/port-manifest.json.tmp.$$" && mv -f "$SD/port-manifest.json.tmp.$$" "$SD/port-manifest.json" || die "Could not write port-manifest.json." 1
  log_ok "manifest: $SD/port-manifest.json ($(jq '.worklist.items | length' "$DOC") item(s), $(jq '.rationale | length' "$DOC") with a rationale)."
fi
[[ "$AS_JSON" == "1" ]] && cat "$DOC.meta"
exit 0
