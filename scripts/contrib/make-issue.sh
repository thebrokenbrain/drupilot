#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/contrib/make-issue.sh
# Generate the Drupal.org "paperwork" for contributing a port (PROMPT 3):
#
#   1. The issue *summary* (rendered from templates/issue-summary.md.tmpl),
#      port-tuned and omitting the sections that do not apply to a
#      behavior-preserving port (Steps to reproduce, UI/API/Data model changes).
#   2. The recommended values for the issue's mandatory *fields* — Title,
#      Category, Priority, Version, Component, Assignee — from the DRUPILOT_ISSUE_*
#      config defaults (env-overridable), with Version derived from --base.
#   3. The short *comment* (templates/issue-comment.md.tmpl) to post when the MR
#      is opened (also usable as the MR description and as the legacy patch
#      comment), referencing the attached .patch.
#
# The Drupal.org issue is created on the WEB (there is no public issue API, and
# the GitLab API is blocked by default), so this script does NOT submit anything
# and needs no credentials or network — it produces ready-to-paste content.
#
# Outputs two files next to the module (or into --output):
#   <module>-issue-summary.md   and   <module>-issue-comment.md
# and prints the recommended field values to stderr. With --json it prints a
# single JSON object on stdout instead.
#
# Usage:
#   make-issue.sh --project NAME [--subject DIR] [--base BASE_VERSION]
#                 [--issue ID] [--comment N] [--description SLUG]
#                 [--patch-name FILE] [--kind mr|patch]
#                 [--title T] [--summary T]
#                 [--problem T] [--resolution T] [--remaining T]
#                 [--prev-major-unverified] [--core-matrix FILE]
#                 [--output DIR] [--json]
#
#   --project      drupal.org project machine name. Auto-detected from --subject.
#   --subject      module/theme dir (detects the name and the default --output).
#   --base         base version branch (e.g. 4.0.x, 11.x). Drives the Version
#                  field (4.0.x -> 4.0.x-dev) and the comment's apply target.
#   --issue        numeric issue id (for the tracking URL and the patch name).
#   --comment      patch comment number, for the derived patch name (default 1).
#   --description  patch description slug (default 'port-to-drupal-<T>', T the
#                  target major: 'port-to-drupal-11' for Drupal 11).
#   --patch-name   explicit patch filename to reference (overrides the derived).
#   --kind         'mr' (default) or 'patch' — wording in the comment.
#   --phase        'port' (default) or 'refactor' — drives the default Problem/
#                  Proposed-resolution prose (a minimal port preserves behavior;
#                  a refactor modernizes to the Drupal 11 way with a major bump).
#   --title        issue title (default: DRUPILOT_ISSUE_TITLE, else
#                  "Drupal <target> compatibility").
#   --summary      one/two-line summary of what the port did (comment body).
#   --problem      Problem/Motivation prose (default: a generic port rationale).
#   --resolution   Proposed resolution prose (default: the minimal-port steps).
#   --remaining    Remaining tasks prose (default: review/test/merge/credit).
#   --prev-major-unverified (alias --d10-unverified, the 0.9 name, kept for
#                  all of 1.x: config/migrations.json value_aliases)
#                  append a "verify Drupal 10 compatibility" item to Remaining
#                  tasks (use when keeping '^10 || ^11' without verifying it).
#                  When a FRESH core-matrix result (verify-core-matrix.sh, same
#                  subject sources) says Drupal 10 is verified-static, the item
#                  becomes "run the suite on Drupal 10" (static check passed on
#                  X.Y.Z); verified-static-above-floor (clean only on a 10.x
#                  newer than the declared floor) keeps an item to verify the
#                  floor and run the suite; when it says failed, an item to fix the reported
#                  Drupal 10 incompatibilities (or drop '^10') is added even
#                  without this flag.
#                  With --subject, each open PHP-window item of the worklist
#                  (a construct removed in the target PHP, a file a window PHP
#                  does not compile, a deprecation to fix by hand) adds a task
#                  too, marked for a re-check when its file changed since.
#   --core-matrix FILE  the verify-core-matrix.sh --json result to read
#                  (default: the subject's persisted core-matrix.json when
#                  --subject is given).
#   --output       directory for the generated files (default: subject dir/cwd).
#   --json         emit a JSON object on stdout instead of the human report.
#
# Exit codes: 0 ok · 1 usage/error.
# =============================================================================
set -euo pipefail

# shellcheck source=../lib/common.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/common.sh"

PROJECT=""
SUBJECT=""
BASE=""
ISSUE=""
COMMENT="1"
DESCRIPTION=""
PATCH_NAME=""
KIND="mr"
PHASE="port"
TITLE=""
SUMMARY=""
PROBLEM=""
RESOLUTION=""
REMAINING=""
D10_UNVERIFIED=0
CORE_MATRIX=""
OUTPUT=""
JSON=0

usage() { print_usage "$0"; }

slugify() {
  printf '%s' "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project) PROJECT="${2:-}"; shift 2;;
    --project=*) PROJECT="${1#*=}"; shift;;
    --subject) SUBJECT="${2:-}"; shift 2;;
    --subject=*) SUBJECT="${1#*=}"; shift;;
    --base) BASE="${2:-}"; shift 2;;
    --base=*) BASE="${1#*=}"; shift;;
    --issue) ISSUE="${2:-}"; shift 2;;
    --issue=*) ISSUE="${1#*=}"; shift;;
    --comment) COMMENT="${2:-}"; shift 2;;
    --comment=*) COMMENT="${1#*=}"; shift;;
    --description) DESCRIPTION="${2:-}"; shift 2;;
    --description=*) DESCRIPTION="${1#*=}"; shift;;
    --patch-name) PATCH_NAME="${2:-}"; shift 2;;
    --patch-name=*) PATCH_NAME="${1#*=}"; shift;;
    --kind) KIND="${2:-}"; shift 2;;
    --kind=*) KIND="${1#*=}"; shift;;
    --phase) PHASE="${2:-}"; shift 2;;
    --phase=*) PHASE="${1#*=}"; shift;;
    --title) TITLE="${2:-}"; shift 2;;
    --title=*) TITLE="${1#*=}"; shift;;
    --summary) SUMMARY="${2:-}"; shift 2;;
    --summary=*) SUMMARY="${1#*=}"; shift;;
    --problem) PROBLEM="${2:-}"; shift 2;;
    --problem=*) PROBLEM="${1#*=}"; shift;;
    --resolution) RESOLUTION="${2:-}"; shift 2;;
    --resolution=*) RESOLUTION="${1#*=}"; shift;;
    --remaining) REMAINING="${2:-}"; shift 2;;
    --remaining=*) REMAINING="${1#*=}"; shift;;
    --prev-major-unverified|--d10-unverified) D10_UNVERIFIED=1; shift;;
    --core-matrix) CORE_MATRIX="${2:-}"; shift 2;;
    --core-matrix=*) CORE_MATRIX="${1#*=}"; shift;;
    --output) OUTPUT="${2:-}"; shift 2;;
    --output=*) OUTPUT="${1#*=}"; shift;;
    --json) JSON=1; shift;;
    -h|--help) usage; exit 0;;
    *) log_warn "Unknown argument: $1"; shift;;
  esac
done

# The target major T, and the major before it (the one a kept range adds).
TMAJ="$(subject_target_major "${SUBJECT:-$PWD}")"
PMAJ=$((TMAJ - 1))

# The default description names the target major (port-to-drupal-11 for T 11).
if [[ -z "$DESCRIPTION" ]]; then
  _tr="$(find_drupal_root "${SUBJECT:-$PWD}" 2>/dev/null || true)"
  DESCRIPTION="$(DRUPILOT_PROJECT_DIR="${DRUPILOT_PROJECT_DIR:-$_tr}" target_patch_desc)"
fi

# Resolve the project machine name from the subject dir when not given.
DETECT_DIR="${SUBJECT:-$PWD}"
if [[ -z "$PROJECT" ]]; then
  PROJECT="$(subject_machine_name "$DETECT_DIR" 2>/dev/null || true)"
fi
[[ -n "$PROJECT" ]] || die "Missing --project NAME (or pass --subject DIR to detect it)." 1

case "$KIND" in
  mr)    KIND_TEXT="merge request";;
  patch) KIND_TEXT="patch";;
  *) die "Invalid --kind '$KIND' (use mr|patch)." 1;;
esac
[[ -z "$ISSUE" || "$ISSUE" =~ ^[0-9]+$ ]] || die "Issue id must be numeric: '$ISSUE'" 1
[[ "$COMMENT" =~ ^[0-9]+$ ]] || die "Comment number must be numeric: '$COMMENT'" 1

# Same project slug as make-patch.sh: the machine name is kept as-is
# (underscores included), per the Drupal.org patch naming convention.
MODULE_SLUG="$(patch_project_slug "$PROJECT")"

# ---------------------------------------------------------------------------
# Recommended field values (DRUPILOT_ISSUE_* defaults; env overrides win).
# ---------------------------------------------------------------------------
[[ -n "$TITLE" ]] || TITLE="$(config_get DRUPILOT_ISSUE_TITLE "")"
[[ -n "$TITLE" ]] || TITLE="Drupal $TMAJ compatibility"
CATEGORY="$(config_get DRUPILOT_ISSUE_CATEGORY "Task")"
PRIORITY="$(config_get DRUPILOT_ISSUE_PRIORITY "Normal")"
COMPONENT="$(config_get DRUPILOT_ISSUE_COMPONENT "Code")"
ASSIGNEE_RAW="$(config_get DRUPILOT_ISSUE_ASSIGNEE "self")"
if [[ "$(lc "$ASSIGNEE_RAW")" == "self" ]]; then
  ASSIGNEE="Yourself (the account opening the issue)"
else
  ASSIGNEE="$ASSIGNEE_RAW"
fi

# Version is derived from the base branch: 4.0.x -> 4.0.x-dev.
if [[ -n "$BASE" ]]; then
  VERSION="${BASE%-dev}-dev"
else
  VERSION="(set to the project's current Drupal $TMAJ dev branch, e.g. 4.0.x-dev)"
fi

# Patch name referenced by the comment.
if [[ -z "$PATCH_NAME" ]]; then
  DESC_SLUG="$(slugify "$DESCRIPTION")"; [[ -n "$DESC_SLUG" ]] || DESC_SLUG="patch"
  if [[ -n "$ISSUE" ]]; then
    PATCH_NAME="$MODULE_SLUG-$DESC_SLUG-$ISSUE-$COMMENT.patch"
  else
    PATCH_NAME="$MODULE_SLUG-$DESC_SLUG.patch"
  fi
fi

# Tracking issue URL.
if [[ -n "$ISSUE" ]]; then
  ISSUE_URL="https://www.drupal.org/project/$PROJECT/issues/$ISSUE"
else
  ISSUE_URL="https://www.drupal.org/project/$PROJECT/issues (the issue you create)"
fi

# Comment apply-target wording.
if [[ -n "$BASE" ]]; then
  BASE_TEXT="$BASE"
else
  BASE_TEXT="the project's Drupal $TMAJ dev branch"
fi

# ---------------------------------------------------------------------------
# Default prose. Phase-aware: a Phase 1 minimal port (default) vs a Phase 2
# "Drupal 11 way" refactor produce a different change-set, so the issue text
# should not always claim "no behavior change". Override any of these via flags.
# ---------------------------------------------------------------------------
case "$(lc "$PHASE")" in port|refactor) : ;; *) PHASE="port";; esac
SYM="$(target_get "$TMAJ" ".minors[\"$(target_released_minor "$TMAJ")\"].symfony_major")"

[[ -n "$PROBLEM" ]] || PROBLEM="\`$PROJECT\` is not yet compatible with Drupal $TMAJ. It uses APIs that were deprecated in Drupal $PMAJ and removed in Drupal $TMAJ, and/or its \`*.info.yml\` \`core_version_requirement\` does not allow \`^$TMAJ\`, so it cannot be installed or run on a Drupal $TMAJ site."

if [[ -z "$RESOLUTION" ]]; then
  if [[ "$PHASE" == "refactor" ]]; then
    RESOLUTION="Make \`$PROJECT\` Drupal $TMAJ compatible AND modernize it to the Drupal $TMAJ way, keeping the public behavior stable:

- Apply the automated \`drupal-rector\` fixes for the removed/deprecated APIs.
- Update \`core_version_requirement\` to \`^$TMAJ\` (a major version bump — see Remaining tasks).
- Modernize: PHP 8 attributes for plugins, dependency injection, strict types, and current Symfony $SYM / Twig 3 / Guzzle 7 idioms; zero deprecations; PHPStan clean at the refactor level.

This is a Phase 2 refactor: the public API/behavior is preserved (the test suite stays green), but the implementation is modernized."
  else
    RESOLUTION="Make \`$PROJECT\` Drupal $TMAJ compatible with the smallest possible change, preserving its current behavior:

- Apply the automated \`drupal-rector\` fixes for the removed/deprecated APIs.
- Update \`core_version_requirement\` to allow \`^$TMAJ\` (keeping \`^$PMAJ\` where the code stays backwards compatible).
- Apply the remaining mechanical fixes Rector cannot make (Twig, CKEditor 5, jQuery UI, Symfony $SYM where applicable).

This is a Phase 1 minimal port: no architectural refactoring and no behavior change."
  fi
fi

[[ -n "$REMAINING" ]] || REMAINING="- [ ] Review the $KIND_TEXT.
- [ ] Run the test suite on Drupal $TMAJ.
- [ ] Maintainer review and merge.
- [ ] Assign credit in the Contribution Record."

# The previous major's verification state (Drupal 10 for T 11) from the core matrix (verify-core-matrix.sh):
# used only when it was computed on the subject's CURRENT sources.
D10_MATRIX=""; D10_MATRIX_VERSIONS=""; D10_MATRIX_ISSUES=""
if [[ -z "$CORE_MATRIX" && -n "$SUBJECT" && -d "$SUBJECT" ]]; then
  CORE_MATRIX="$(core_matrix_file "$(cd "$SUBJECT" && pwd)")"
fi
if [[ -n "$CORE_MATRIX" && -r "$CORE_MATRIX" ]] && have_cmd jq \
   && jq -e '.tool == "verify-core-matrix"' "$CORE_MATRIX" >/dev/null 2>&1; then
  _fresh=1
  if [[ -n "$SUBJECT" && -d "$SUBJECT" ]]; then
    [[ "$(jq -r '.subject_digest // empty' "$CORE_MATRIX")" == "$(subject_digest "$SUBJECT")" ]] || _fresh=0
  fi
  if [[ "$_fresh" == 1 ]]; then
    D10_MATRIX="$(jq -r '.d10_support // empty' "$CORE_MATRIX")"
    D10_MATRIX_VERSIONS="$(jq -r --arg p "$PMAJ" '[.legs[]? | select(.core | test("^\($p)(\\.|$)")) | (.version // .core)] | join(", ")' "$CORE_MATRIX")"
    D10_MATRIX_ISSUES="$(jq -r --arg p "$PMAJ" '[.legs[]? | select(.core | test("^\($p)(\\.|$)")) | (.phpstan.incompatible // 0) + ([.lint[]? | .errors // 0] | add // 0)] | add // 0' "$CORE_MATRIX")"
  else
    log_warn "The core-matrix result in $CORE_MATRIX was computed on different sources; ignoring it (re-run verify-core-matrix.sh)."
  fi
fi

# When '^10 || ^11' (T 11) is declared without verifying Drupal 10, make that an explicit
# task so the dual-support claim is not silently trusted. A fresh static check
# narrows the task to the runtime; a failed one adds a fix task.
if [[ "$D10_MATRIX" == "failed" ]]; then
  REMAINING="$REMAINING
- [ ] Fix the Drupal $PMAJ incompatibilities the static core check found on Drupal $D10_MATRIX_VERSIONS ($D10_MATRIX_ISSUES finding(s): PHPStan / php -l), or drop '^$PMAJ' from core_version_requirement."
elif [[ "$D10_UNVERIFIED" == "1" && "$D10_MATRIX" == "verified-static-above-floor" ]]; then
  REMAINING="$REMAINING
- [ ] Verify the declared Drupal $PMAJ floor ($(jq -r '.d10_floor // empty' "$CORE_MATRIX")): the static core check is clean on Drupal $D10_MATRIX_VERSIONS only, so an API added after the floor would still fail there. Also run the test suite on Drupal $PMAJ (the runtime was not tested)."
elif [[ "$D10_UNVERIFIED" == "1" && "$D10_MATRIX" == "verified-static" ]]; then
  REMAINING="$REMAINING
- [ ] Run the test suite on Drupal $PMAJ — Drupal $PMAJ compatibility is verified statically only (PHPStan + php -l clean on Drupal $D10_MATRIX_VERSIONS); the runtime was not tested there."
elif [[ "$D10_UNVERIFIED" == "1" ]]; then
  REMAINING="$REMAINING
- [ ] Verify Drupal $PMAJ compatibility (install on a Drupal $PMAJ site, or run the suite against Drupal $PMAJ) — the '^$PMAJ || ^$TMAJ' support is declared but not verified."
fi

# The PHP window's constructs left for a person (the worklist, when its
# extraction saw the current sources: php_window_items): one task each.
if [[ -n "$SUBJECT" && -d "$SUBJECT" ]] && have_cmd jq; then
  _pw="$(php_window_items "$(cd "$SUBJECT" && pwd)" | jq -r '.[]
    | "- [ ] \(if .blocking then "Fix" else "Review" end) `\(.file)` for the PHP window (\(.reason)): \((.messages | unique | join("; ")) // "")"
      + (if .fresh then "" else " (found before the file last changed: re-check it)" end)' 2> /dev/null || true)"
  if [[ -n "$_pw" ]]; then
    REMAINING="$REMAINING
$_pw"
  fi
  # The core removals left for a person (removal_items, ADR 0031): one task each.
  _rm="$(removal_items "$(cd "$SUBJECT" && pwd)" | jq -r '.[]
    | "- [ ] \(if .blocking then "Resolve" else "Review" end) `\(.file)`: what the target removes from core (\(.reason)): \((.messages | unique | join("; ")) // "")"
      + (if .fresh then "" else " (found before the sources last changed: re-check it)" end)' 2> /dev/null || true)"
  if [[ -n "$_rm" ]]; then
    REMAINING="$REMAINING
$_rm"
  fi
fi

[[ -n "$SUMMARY" ]] || SUMMARY="It applies the automated \`drupal-rector\` fixes plus the minimal manual changes required for Drupal $TMAJ, and updates \`core_version_requirement\` accordingly."

# ---------------------------------------------------------------------------
# Render the templates. Tokens come from exported env vars; a literal,
# index-based substitution avoids any special-character pitfalls and supports
# multi-line values.
# ---------------------------------------------------------------------------
render() {  # render <template_file>
  awk '
    function repl(s, tok, val,   p) {
      p = index(s, tok)
      while (p > 0) { s = substr(s, 1, p - 1) val substr(s, p + length(tok)); p = index(s, tok) }
      return s
    }
    /^[[:space:]]*<!--/ { skip = 1 }            # drop the leading HTML comment
    skip { if ($0 ~ /-->/) skip = 0; next }
    {
      line = $0
      line = repl(line, "{{PROJECT}}",            ENVIRON["T_PROJECT"])
      line = repl(line, "{{PROBLEM_MOTIVATION}}",  ENVIRON["T_PROBLEM"])
      line = repl(line, "{{PROPOSED_RESOLUTION}}", ENVIRON["T_RESOLUTION"])
      line = repl(line, "{{REMAINING_TASKS}}",     ENVIRON["T_REMAINING"])
      line = repl(line, "{{TARGET_MAJOR}}",        ENVIRON["T_TARGET_MAJOR"])
      line = repl(line, "{{KIND}}",                ENVIRON["T_KIND"])
      line = repl(line, "{{SUMMARY}}",             ENVIRON["T_SUMMARY"])
      line = repl(line, "{{PATCH_NAME}}",          ENVIRON["T_PATCH_NAME"])
      line = repl(line, "{{BASE}}",                ENVIRON["T_BASE"])
      line = repl(line, "{{ISSUE_URL}}",           ENVIRON["T_ISSUE_URL"])
      print line
    }
  ' "$1"
}

export T_PROJECT="$PROJECT" T_PROBLEM="$PROBLEM" T_RESOLUTION="$RESOLUTION" \
       T_REMAINING="$REMAINING" T_KIND="$KIND_TEXT" T_SUMMARY="$SUMMARY" \
       T_TARGET_MAJOR="$TMAJ" T_PATCH_NAME="$PATCH_NAME" T_BASE="$BASE_TEXT" T_ISSUE_URL="$ISSUE_URL"

TPL_DIR="$(plugin_root)/templates"
SUMMARY_TPL="$TPL_DIR/issue-summary.md.tmpl"
COMMENT_TPL="$TPL_DIR/issue-comment.md.tmpl"
[[ -r "$SUMMARY_TPL" ]] || die "Template not found: $SUMMARY_TPL" 1
[[ -r "$COMMENT_TPL" ]] || die "Template not found: $COMMENT_TPL" 1

SUMMARY_BODY="$(render "$SUMMARY_TPL")"
COMMENT_BODY="$(render "$COMMENT_TPL")"

# ---------------------------------------------------------------------------
# Write the artifacts.
# ---------------------------------------------------------------------------
if [[ -z "$OUTPUT" ]]; then
  if [[ -n "$SUBJECT" && -d "$SUBJECT" ]]; then OUTPUT="$SUBJECT"; else OUTPUT="$PWD"; fi
fi
mkdir -p "$OUTPUT"
OUTPUT_ABS="$(cd "$OUTPUT" && pwd)"
SUMMARY_FILE="$OUTPUT_ABS/$MODULE_SLUG-issue-summary.md"
COMMENT_FILE="$OUTPUT_ABS/$MODULE_SLUG-issue-comment.md"
printf '%s\n' "$SUMMARY_BODY" > "$SUMMARY_FILE"
printf '%s\n' "$COMMENT_BODY" > "$COMMENT_FILE"

# ---------------------------------------------------------------------------
# Report.
# ---------------------------------------------------------------------------
if [[ "$JSON" == "1" ]]; then
  jq -n \
    --arg title "$TITLE" --arg category "$CATEGORY" --arg priority "$PRIORITY" \
    --arg version "$VERSION" --arg component "$COMPONENT" --arg assignee "$ASSIGNEE" \
    --arg summary_file "$SUMMARY_FILE" --arg comment_file "$COMMENT_FILE" \
    --arg summary "$SUMMARY_BODY" --arg comment "$COMMENT_BODY" \
    --arg d10 "$D10_MATRIX" --arg d10v "$D10_MATRIX_VERSIONS" \
    '{fields: {title:$title, category:$category, priority:$priority,
               version:$version, component:$component, assignee:$assignee},
      summary_file:$summary_file, comment_file:$comment_file,
      d10_verification: (if $d10 == "" then null else {d10_support: $d10, cores: $d10v} end),
      summary:$summary, comment:$comment}'
  exit 0
fi

log_step "Issue paperwork for $PROJECT"
hr
log_info "Recommended issue fields (the issue is created on the web; paste these):"
log_plain "   Title:     $TITLE"
log_plain "   Category:  $CATEGORY"
log_plain "   Priority:  $PRIORITY"
log_plain "   Version:   $VERSION"
log_plain "   Component: $COMPONENT   (verify against this project's own component list)"
log_plain "   Assignee:  $ASSIGNEE"
hr
log_ok "Issue summary written: $SUMMARY_FILE"
log_ok "Issue/MR comment written: $COMMENT_FILE"
log_info "Paste the summary into the issue's 'Issue summary' field, and use the"
log_info "comment when you open the merge request (it references the .patch)."
log_warn "Credit reminder: maintainers assign credit via the issue's Contribution Record."

# Machine-readable: the two file paths on STDOUT (tab-separated).
printf '%s\t%s\n' "$SUMMARY_FILE" "$COMMENT_FILE"
exit 0
