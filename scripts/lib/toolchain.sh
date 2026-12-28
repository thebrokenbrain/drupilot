#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/lib/toolchain.sh
# The dev toolchain: the known-good reference (cells), Rector's configs
# (the PHP floor, the compat pass), crash detection and smoke tests.
#
# Part of the shared library: scripts/lib/common.sh sources it with the other
# domain libs (never source it alone); see common.sh for the conventions.
# =============================================================================

# rector_php_set_arg [ver] -> the named argument of Rector's ->withPhpSets()
# for a PHP target: 8.3 -> php83, 8.4 -> php84. A target flagged unconfirmed
# (PHP 8.5) or not recognised falls back to the highest confirmed supported
# version (php84 by default) with a warning on STDERR: the matching Rector
# LevelSet may not exist in the installed Rector, so it is never assumed.
rector_php_set_arg() {
  local v="${1:-$(resolve_php_target)}" file best=""
  if [[ "$v" =~ ^8\.[0-9]$ ]] && ! php_target_unconfirmed "$v"; then
    printf 'php%s' "${v//./}"; return 0
  fi
  file="$(drupilot_config_file)"
  if [[ -r "$file" ]] && have_cmd jq; then
    best="$(jq -r '(.php_support.unconfirmed // []) as $u
                   | [(.php_support.supported // [])[] | select(. as $s | $u | index($s) | not)]
                   | sort_by(split(".") | map(tonumber)) | last // empty' "$file" 2>/dev/null || true)"
  fi
  [[ "$best" =~ ^8\.[0-9]$ ]] || best="8.4"
  log_warn "PHP target '$v' is not a PHP set drupilot confirmed in Rector; using php${best//./} (PHP $best)."
  printf 'php%s' "${best//./}"
  return 0
}

# The PHP floor of the Rector configs (ADR 0002). templates/rector.php.tmpl
# runs the main pass at the floor L: ->withPhpVersion(PhpVersion::PHP_<L>) and
# ->withPhpSets(php<L>: true), so no version-bound rule and no level set above
# L applies. templates/rector-compat.php.tmpl is the narrow compat pass, run
# right after the official one: the PHP deprecation fixes whose output still
# runs on L, generated from config/php/rules.json (php_compat_pass_rules, the
# plan's rector.compat_rules) and checked against the installed Rector's rule
# audit (rector_compat_list, ADR 0030).

# _rector_range_legs RANGE -> one caret leg per alternative of a core range,
# one per line ("^10.3"), or "?" for an alternative it cannot read. ^X.Y,
# ~X.Y, X.Y.*, X.x and a bare version read as ^X.Y; an open >=X.Y as ^X.Y plus
# ^M for every higher major the version data holds.
_rector_range_legs() {
  local alt maj min f m dir
  local re_c='^[~^]?v?([0-9]+)(\.([0-9]+|[*xX]))?(\.([0-9]+|[*xX]))?$' re_ge='^>=?v?([0-9]+)(\.([0-9]+))?(\.[0-9]+)?$'
  dir="$(version_data_dir)"
  while IFS= read -r alt; do
    alt="$(printf '%s' "$alt" | tr -d " \"'")"
    [[ -n "$alt" ]] || continue
    if [[ "$alt" =~ $re_c ]]; then
      maj="${BASH_REMATCH[1]}"; min="${BASH_REMATCH[3]}"
      case "$min" in ''|'*'|x|X) min=0;; esac
      printf '^%s.%s\n' "$maj" "$min"
    elif [[ "$alt" =~ $re_ge ]]; then
      maj="${BASH_REMATCH[1]}"; min="${BASH_REMATCH[3]:-0}"
      printf '^%s.%s\n' "$maj" "$min"
      for f in "$dir"/targets/*.json; do
        [[ -f "$f" ]] || continue
        m="${f##*/}"; m="${m%.json}"
        [[ "$m" =~ ^[0-9]+$ ]] && (( m > maj )) && printf '^%s\n' "$m"
      done
    else
      printf '?\n'
    fi
  done <<EOF
$(printf '%s\n' "${1:-}" | tr '|' '\n')
EOF
  return 0
}

# _rector_leg_major ^X.Y -> X
_rector_leg_major() { local l="${1#^}"; printf '%s' "${l%%.*}"; }

# range_php_ceiling CONSTRAINT -> the highest PHP a core minor of CONSTRAINT
# supports, read leg by leg as rector_php_bounds does (a leg whose minor is
# not verified yet is bounded by its major's verified minors; a leg the data
# does not hold adds nothing), so one unknown leg (^9.5) never hides the
# others; nothing when no leg is known.
range_php_ceiling() {
  local leg b hi=""
  while IFS= read -r leg; do
    [[ -n "$leg" && "$leg" != "?" ]] || continue
    b="$(php_bounds_for_range "$leg")"
    [[ -n "$b" ]] || b="$(php_bounds_for_range "^$(_rector_leg_major "$leg")")"
    [[ "${b##* }" =~ ^[0-9]+\.[0-9]+$ ]] || continue
    if [[ -z "$hi" ]] || ! version_ge "$hi" "${b##* }"; then hi="${b##* }"; fi
  done <<EOF
$(_rector_range_legs "${1:-}")
EOF
  printf '%s' "$hi"
  return 0
}

# rector_php_bounds <subject_dir> [php_target] -> "L U".
# L, the floor, is the highest of the lowest PHP the declared core range
# supports (core-strategy.sh's recommendation, which honors
# DRUPILOT_CORE_TARGET_STRATEGY; each of its legs through
# php_bounds_for_range) and the floor of the require.php composer will
# enforce (core-strategy's require_php, which honors
# DRUPILOT_REQUIRE_PHP_FLOOR, else the subject's own; only when the subject
# has a composer.json), never above the PHP target P. A leg whose minor is not
# verified yet is bounded by its major's verified minors. When a leg is one
# the version data does not hold (a Drupal 9 leg kept as-is, an unusual
# constraint), the range floor is unknown: L is the enforced require.php
# floor, else the lowest PHP the data knows, with a warning. U, the highest
# PHP the code must run on, is max(P, the highest ceiling of the known legs).
rector_php_bounds() {
  local subj="${1:-}" p="${2:-}" cs="" req="" rphp="" leg b lo="" hi="" f="" unknown=1 n=0
  [[ -n "$p" ]] || p="$(resolve_php_target)"
  if [[ -n "$subj" && -d "$subj" ]] && have_cmd jq; then
    cs="$(DRUPILOT_PHP_TARGET="$p" bash "$(plugin_root)/scripts/analysis/core-strategy.sh" --subject "$subj" --json 2>/dev/null </dev/null || true)"
    req="$(printf '%s' "$cs" | jq -r '.recommended_core_version_requirement // empty' 2>/dev/null || true)"
    if [[ -f "$subj/composer.json" ]]; then
      rphp="$(printf '%s' "$cs" | jq -r '.require_php // empty' 2>/dev/null || true)"
      [[ -n "$rphp" ]] || rphp="$(jq -r '.require.php // empty' "$subj/composer.json" 2>/dev/null || true)"
      f="$(php_constraint_floor "$rphp")"
    fi
    if [[ -n "$req" ]]; then
      unknown=0
      while IFS= read -r leg; do
        [[ -n "$leg" ]] || continue
        b=""; [[ "$leg" == "?" ]] || b="$(php_bounds_for_range "$leg")"
        if [[ -z "$b" && "$leg" != "?" && -r "$(version_data_dir)/targets/$(_rector_leg_major "$leg").json" ]]; then
          # The major is in the data but no verified minor reaches the leg's
          # (^11.5 before 11.5 is verified): its verified minors bound it. A
          # major with no verified minor at all (a future one) adds nothing.
          b="$(php_bounds_for_range "^$(_rector_leg_major "$leg")")"
          [[ -n "$b" ]] || continue
        fi
        n=$((n + 1))
        if [[ -z "$b" ]]; then unknown=1; continue; fi
        if [[ -z "$lo" ]] || ! version_ge "${b%% *}" "$lo"; then lo="${b%% *}"; fi
        if [[ -z "$hi" ]] || ! version_ge "$hi" "${b##* }"; then hi="${b##* }"; fi
      done <<EOF
$(_rector_range_legs "$req")
EOF
      [[ "$n" -gt 0 ]] || unknown=1
    fi
  fi
  if [[ "$unknown" == "1" ]]; then
    lo="$f"
    # A range drupilot could not bound (not no range at all: then P).
    if [[ -z "$lo" && -n "$req" ]]; then
      lo="$(jq -r '.versions | keys | sort_by(split(".") | map(tonumber)) | .[0] // empty' \
        "$(version_data_dir)/php/versions.json" 2>/dev/null || true)"
      log_warn "The PHP floor of the core range '$req' is not in drupilot's version data and no composer require.php bounds it: Rector targets PHP ${lo:-$p}, the lowest PHP drupilot knows."
    fi
  elif [[ -n "$f" ]] && ! version_ge "$lo" "$f"; then
    lo="$f"
  fi
  [[ -n "$lo" ]] || lo="$p"
  [[ -n "$hi" ]] || hi="$p"
  version_ge "$p" "$lo" || lo="$p"
  version_ge "$hi" "$p" || hi="$p"
  printf '%s %s' "$lo" "$hi"
  return 0
}

# rector_compat_needed LIST -> 0 when the compat pass has a rule to run: LIST
# (rector_compat_list's JSON array) is not empty.
rector_compat_needed() {
  [[ -n "${1:-}" ]] && have_cmd jq || return 1
  printf '%s' "$1" | jq -e 'type == "array" and length > 0' > /dev/null 2>&1
}

# rector_floor_tokens L -> the template tokens of a floor, one KEY=VALUE per
# line: PHP_FLOOR=8.1, PHP_FLOOR_ID=PHP_81 (Rector's PhpVersion constant) and
# PHP_FLOOR_SET=php81 (the ->withPhpSets() argument; an unconfirmed 8.5 floor
# gets rector_php_set_arg's php84, since no php85 set is assumed), and the same
# two under rector.php v5's names, PHP_VERSION_L and PHP_SETS_L. Returns 1
# when L is not a PHP minor.
rector_floor_tokens() {
  local l="${1:-}" set
  [[ "$l" =~ ^[0-9]\.[0-9]$ ]] || return 1
  if php_target_unconfirmed "$l"; then set="$(rector_php_set_arg "$l" 2>/dev/null)"; else set="php${l//./}"; fi
  printf 'PHP_FLOOR=%s\nPHP_FLOOR_ID=PHP_%s\nPHP_FLOOR_SET=%s\nPHP_VERSION_L=PHP_%s\nPHP_SETS_L=%s\n' \
    "$l" "${l//./}" "$set" "${l//./}" "$set"
  return 0
}

# rector_sets_block PLAN -> rector.php v5's {{RECTOR_SETS}}: one quoted,
# comma-ended constant name per line (  'DrupalRector\\Set\\Drupal10SetList::DRUPAL_100',)
# for the plan's rector.drupal_sets then rector.breaking_sets, in order, from
# the Drupal 8 family on (ADR 0034). When the plan enables rector.tests_pass, its
# PHPUnit sets (Rector\PHPUnit\Set\PHPUnitSetList::..., ADR 0032) come first, on
# one line that adds them only when the first Drupal set resolves: Rector runs
# a node's rules in the order they were registered, so its annotation rules
# convert before drupal-rector's, whose own (#[RunTestsInSeparateProcesses],
# #[TestWith]) then find the attribute or no annotation instead of adding a
# second one; their rules need drupal-rector's bootstrap file to see Drupal's
# test base classes; and rector.php's "no Drupal set resolves" stop must still
# fire without drupal-rector (Rector bundles the PHPUnit sets).
rector_sets_block() {
  printf '%s' "${1:-}" | jq -r '([(.rector.drupal_sets // [])[], (.rector.breaking_sets // [])[]]
      | map(select(test("^Drupal[0-9]+SetList::DRUPAL_[0-9]+(_BREAKING)?$")
                   and ((capture("^Drupal(?<n>[0-9]+)SetList").n | tonumber) >= 8)))) as $d
    | (if (.rector.tests_pass // null | type) == "object" and .rector.tests_pass.enabled == true and ($d | length) > 0
       then [(.rector.tests_pass.sets // [])[] | select(type == "string" and test("^Rector\\\\PHPUnit\\\\Set\\\\PHPUnitSetList::[A-Z_]+$"))
             | "\u0027" + (split("\\") | join("\\\\")) + "\u0027"]
            | if length == 0 then empty else
                "  // The tests pass (ADR 0032), first and only next to drupal-rector, whose",
                "  // bootstrap file its rules need to see Drupal\u0027s test base classes.",
                "  ...(defined(\u0027DrupalRector\\\\Set\\\\" + $d[0] + "\u0027) ? [" + join(", ") + "] : []),"
              end
       else empty end),
      ($d[] | "  \u0027DrupalRector\\\\Set\\\\" + . + "\u0027,")' 2> /dev/null || true
  return 0
}

# rector_skip_block PLAN -> rector.php's {{SKIP_RULES}}: the plan's
# rector.skip FQCNs, one quoted, comma-ended PHP string per line, backslashes
# doubled (  'Rector\\Php81\\Rector\\Array_\\ArrayToFirstClassCallableRector',).
# The skips of today's data the plan lacks (plan_rector_skip) follow its own:
# the data's deny list is a floor no frozen plan lowers, so a plan frozen
# before a rule was found unsafe (or before ADR 0030 opened its polyfills)
# never runs it. When the plan enables rector.tests_pass, its skip list
# follows, under a comment (ADR 0032: drupal-rector converts those
# annotations itself).
rector_skip_block() {
  printf '%s' "${1:-}" | jq -r --argjson x "$(plan_rector_skip)" '
    def fqcn: select(type == "string" and test("^[A-Za-z0-9_\\\\]+$"));
    def php_str: "  \u0027" + (split("\\") | join("\\\\")) + "\u0027,";
    (.rector.skip // []) as $s | ($s + ($x - $s)) as $base
    | ($base[] | fqcn | php_str),
      (if (.rector.tests_pass // null | type) == "object" and .rector.tests_pass.enabled == true
       then [(.rector.tests_pass.skip // [])[] | fqcn] - $base
            | if length == 0 then empty else
                "  // The tests pass (ADR 0032): drupal-rector converts @group itself, and",
                "  // keeps the annotation an older core of the range still reads.",
                (.[] | php_str)
              end
       else empty end)' 2> /dev/null || true
  return 0
}

# rector_bc_block PLAN -> rector.php v5's {{BC_BLOCK}}: with the plan's
# rector.bc enabled, a wrapper that registers drupal-rector's settings with
# backwards-compatible rewrites (DeprecationHelper) for every core from
# rector.bc.min_core on (ADR 0017 item 2); with it off (enabled false: the
# range admits one minor, or a core older than PLAN_BC_MIN_CORE, where
# DeprecationHelper does not exist yet), a wrapper that turns them off, since
# drupal-rector's own default wraps every change newer than its minimum in a
# DeprecationHelper call such a core cannot load (lab L-1.0-D9); nothing for
# a plan without rector.bc, so drupal-rector keeps its default, as in 0.9.
# Before either, when the plan runs a Drupal 8 or 9 family, a wrapper that
# turns off the "TODO: Drupal Rector Notice" comments their rules leave in the
# code (AddCommentService; ADR 0034).
rector_bc_block() {
  local min en
  if [[ -n "${1:-}" ]] && printf '%s' "$1" | jq -e 'any((.rector.drupal_sets // [])[]; test("^Drupal[89]SetList::"))' > /dev/null 2>&1; then
    cat <<'EOF'

// The Drupal 8 and 9 rules would leave "TODO: Drupal Rector Notice" comments
// in the code: drupilot reviews the diff instead.
$drupilotConfig = static function (RectorConfig $rectorConfig) use ($drupilotConfig): void {
  $drupilotConfig($rectorConfig);
  if (class_exists(\DrupalRector\Services\AddCommentService::class)) {
    $rectorConfig->singleton(\DrupalRector\Services\AddCommentService::class, static fn () => new \DrupalRector\Services\AddCommentService(false));
  }
};
EOF
  fi
  en="$(printf '%s' "${1:-}" | jq -r '.rector.bc.enabled | if type == "boolean" then tostring else empty end' 2> /dev/null || true)"
  min="$(printf '%s' "${1:-}" | jq -r 'select(.rector.bc.enabled == true) | .rector.bc.min_core // empty' 2> /dev/null || true)"
  if [[ "$en" == "false" ]]; then
    cat <<EOF

// No backwards-compatible rewrites (the plan's rector.bc is off: the declared
// range admits one minor only, or a core older than $PLAN_BC_MIN_CORE, which has no
// DeprecationHelper). Rector writes each replacement directly.
\$drupilotConfig = static function (RectorConfig \$rectorConfig) use (\$drupilotConfig): void {
  \$drupilotConfig(\$rectorConfig);
  if (class_exists(\\DrupalRector\\Services\\DrupalRectorSettings::class)
      && method_exists(\\DrupalRector\\Services\\DrupalRectorSettings::class, 'disableBackwardCompatibility')) {
    \$rectorConfig->singleton(\\DrupalRector\\Services\\DrupalRectorSettings::class, static fn () => (new \\DrupalRector\\Services\\DrupalRectorSettings())
      ->disableBackwardCompatibility());
  }
};
EOF
    return 0
  fi
  [[ "$min" =~ ^[0-9]+\.[0-9]+$ ]] || return 0
  cat <<EOF

// Backwards-compatible rewrites (DeprecationHelper) for every core the declared
// range keeps, from $min on (the plan's rector.bc).
\$drupilotConfig = static function (RectorConfig \$rectorConfig) use (\$drupilotConfig): void {
  \$drupilotConfig(\$rectorConfig);
  if (class_exists(\\DrupalRector\\Services\\DrupalRectorSettings::class)) {
    \$rectorConfig->singleton(\\DrupalRector\\Services\\DrupalRectorSettings::class, static fn () => (new \\DrupalRector\\Services\\DrupalRectorSettings())
      ->enableBackwardCompatibility()
      ->setMinimumCoreVersionSupported('$min.0'));
  }
};
EOF
  return 0
}

# rector_polyfills_block PLAN -> rector.php's {{POLYFILLS}} (ADR 0002 item 6,
# ADR 0030): a wrapper that hands Rector the polyfill packages every core of
# the plan's range ships (plan_polyfills), so the PHP_POLYFILLS rules follow
# the declared range and never the test-bed's composer.json; an empty list
# too, which keeps them off. RectorConfig::polyfillPackages() is @internal:
# a Rector without it keeps reading composer.json.
rector_polyfills_block() {
  local list
  list="$(plan_polyfills "${1:-}" | jq -r '.[] | select(type == "string" and test("^symfony/polyfill-[a-z0-9-]+$"))
    | "    \u0027" + . + "\u0027,"' 2> /dev/null || true)"
  printf '\n// The polyfills every core of the declared range ships (the plan'"'"'s\n'
  printf '// rector.polyfills): Rector reads them here, never from the composer.json\n'
  printf '// of the test-bed.\n'
  printf '$drupilotConfig = static function (RectorConfig $rectorConfig) use ($drupilotConfig): void {\n'
  printf '  $drupilotConfig($rectorConfig);\n'
  printf '  if (method_exists($rectorConfig, '"'"'polyfillPackages'"'"')) {\n'
  if [[ -n "$list" ]]; then
    printf '    $rectorConfig->polyfillPackages([\n%s\n    ]);\n' "$(printf '%s\n' "$list" | sed 's/^/  /')"
  else
    printf '    $rectorConfig->polyfillPackages([]);\n'
  fi
  printf '  }\n};\n'
  return 0
}

# rector_installed_version ROOT -> the version of rector/rector installed in
# ROOT: composer.lock's, else the PACKAGE_VERSION its VersionResolver declares
# (a tree installed without a lock); nothing without Rector.
rector_installed_version() {
  local root="${1:-}" v
  v="$(installed_package_version "$root" rector/rector)"
  [[ -n "$v" ]] || v="$(sed -n "s/.*const PACKAGE_VERSION = '\([^']*\)';.*/\1/p" "$root/vendor/rector/rector/src/Application/VersionResolver.php" 2> /dev/null | sed -n '1p')"
  printf '%s' "$v"
  return 0
}

# rector_audit_cached ROOT -> the rule audit the root's lock keeps for the
# Rector installed there (.rector_rule_audit, written by
# scripts/analysis/rector-rule-audit.sh): its rules array, compact; nothing
# when the lock holds none or one for another Rector version
# (rector_installed_version).
rector_audit_cached() {
  local root="${1:-}" v f
  [[ -n "$root" ]] && have_cmd jq || return 0
  v="$(rector_installed_version "$root")"
  [[ -n "$v" ]] || return 0
  # Read-only: lock_path never creates or moves a lock (a --dry-run reads it).
  f="$(lock_path "$root" 2> /dev/null || true)"
  [[ -n "$f" && -r "$f" ]] || return 0
  jq -c --arg v "$v" '.rector_rule_audit | select(type == "object" and .rector_version == $v)
    | .rules | select(type == "array")' "$f" 2> /dev/null || true
  return 0
}

# rector_audit_ensure ROOT -> rector_audit_cached ROOT, after running
# scripts/analysis/rector-rule-audit.sh when the lock holds no audit for the
# Rector installed there; nothing when there is no Rector or the audit cannot
# run (no PHP): the compat pass then follows config/php/rules.json alone.
rector_audit_ensure() {
  local root="${1:-}" a why
  [[ -n "$root" && -d "$root/vendor/rector/rector" ]] || return 0
  a="$(rector_audit_cached "$root")"
  if [[ -z "$a" ]]; then
    why="$("${BASH:-bash}" "$(plugin_root)/scripts/analysis/rector-rule-audit.sh" --root "$root" 2>&1 > /dev/null < /dev/null || true)"
    why="$(printf '%s\n' "$why" | sed -n '/[^[:space:]]/h;${x;p;}' | cut -c1-300)"
    a="$(rector_audit_cached "$root")"
    [[ -n "$a" ]] || log_warn "No Rector rule audit for $root (scripts/analysis/rector-rule-audit.sh): the compat pass follows config/php/rules.json alone. ${why:-}"
  fi
  [[ -z "$a" ]] || printf '%s' "$a"
  return 0
}

# rector_compat_list PLAN L U [AUDIT] -> the compat pass's rules, one JSON
# array: the plan's (plan_compat_rules PLAN L U). With AUDIT (a
# rector_audit_cached rules array), the rules the installed Rector does not
# have are left out, and so are those its PHP sets put at or below the floor's
# level set (the main pass runs them): the audit and the allowlist give the
# list (AR-11, ADR 0030).
rector_compat_list() {
  local rules audit="${4:-}"
  rules="$(plan_compat_rules "${1:-}" "${2:-}" "${3:-}")"
  [[ -n "$rules" ]] || rules='[]'
  if [[ -n "$audit" ]]; then
    printf '%s' "$rules" | jq -c --argjson a "$audit" --arg S "$(_php_level_set_php "${2:-}")" '
      def vn: split(".") | map(tonumber? // 0);
      ([$a[] | {key: .rule, value: [(.sets // [])[] | capture("^PHP_(?<x>[0-9])(?<y>[0-9])$") | "\(.x).\(.y)"]}] | from_entries) as $sets
      | map(select(. as $r | $sets | has($r)) | select(. as $r | ($S == "") or ([$sets[$r][] | select(vn <= ($S | vn))] | length == 0)))' \
      2> /dev/null || printf '%s' "$rules"
  else
    printf '%s' "$rules"
  fi
  return 0
}

# rector_compat_rules_block LIST -> rector-compat.php's {{COMPAT_RULES}}: one
# quoted, comma-ended PHP string per rule of LIST, backslashes doubled.
rector_compat_rules_block() {
  printf '%s' "${1:-}" | jq -r '.[] | select(type == "string" and test("^[A-Za-z0-9_\\\\]+$"))
    | "  \u0027" + (split("\\") | join("\\\\")) + "\u0027,"' 2> /dev/null || true
  return 0
}

# rector_compat_php_id LIST [AUDIT] -> rector-compat.php's
# {{COMPAT_PHP_VERSION}}, Rector's PhpVersion constant name (PHP_84): the
# highest PHP among LIST's rules at which Rector's PhpVersionedFilter keeps
# them, their audited min_php (AUDIT), else their php/rules.json
# deprecated_in, else removed_in. Nothing (return 1) when LIST is empty.
rector_compat_php_id() {
  local list="${1:-}" audit="${2:-[]}" f v
  f="$(version_data_dir)/php/rules.json"
  [[ -n "$list" && -r "$f" ]] && have_cmd jq || return 1
  [[ -n "$audit" ]] || audit='[]'
  v="$(jq -r --argjson list "$list" --argjson a "$audit" '
    def vn: split(".") | map(tonumber? // 0);
    ([$a[] | {key: .rule, value: .min_php}] | from_entries) as $min
    | ([.rules[] | select(.rule != null) | {key: .rule, value: (.deprecated_in // .removed_in)}] | from_entries) as $dep
    | [$list[] | ($min[.] // $dep[.]) | select(type == "string")] | sort_by(vn) | last // empty' "$f" 2> /dev/null || true)"
  [[ "$v" =~ ^[0-9]+\.[0-9]+$ ]] || return 1
  printf 'PHP_%s' "${v//./}"
  return 0
}

# php_cli_image X.Y -> the official php CLI image of a PHP minor
# (config/php/versions.json docker_cli_image), else php:X.Y-cli; nothing
# (return 1) when X.Y is not a minor.
php_cli_image() {
  local v="${1:-}" f img=""
  [[ "$v" =~ ^[0-9]+\.[0-9]+$ ]] || return 1
  f="$(version_data_dir)/php/versions.json"
  if [[ -r "$f" ]] && have_cmd jq; then
    img="$(jq -r --arg v "$v" '.versions[$v].docker_cli_image // empty' "$f" 2> /dev/null || true)"
  fi
  printf '%s' "${img:-php:$v-cli}"
  return 0
}

# php_lint_docker X.Y DIR SCRIPT OUT [ERR] -> run the POSIX sh lint SCRIPT over
# DIR in a throwaway container of php_cli_image X.Y (pulled once; the pull and
# the run bounded by 300 s each), with no network. The tree is streamed in with
# tar, .git, vendor and node_modules left out (no bind mount: nothing on the
# host is relabelled or written), the script passed as an argument. SCRIPT's STDOUT goes to OUT, its STDERR to
# ERR (default: dropped). Prints the status: ran; skipped (no Docker daemon,
# or the image could not be pulled); error (the run failed).
php_lint_docker() {
  local php="${1:-}" dir="${2:-}" script="${3:-}" out="${4:-}" err="${5:-/dev/null}" image st="ran"
  [[ -n "$out" ]] && : > "$out"
  image="$(php_cli_image "$php")" && [[ -d "$dir" && -r "$script" && -n "$out" ]] || { printf 'error'; return 0; }
  docker_daemon_up || { printf 'skipped'; return 0; }
  if ! docker image inspect "$image" < /dev/null > /dev/null 2>&1; then
    log_info "Pulling $image for the PHP $php lint (once)."
    run_with_timeout 300 docker pull -q "$image" < /dev/null > /dev/null 2>&1 || { printf 'skipped'; return 0; }
  fi
  # The script travels as an argument, not in the archive: a `-C` between
  # members is not portable (BusyBox tar applies it to the whole list).
  ( cd "$dir" && tar -cf - --exclude=.git --exclude=vendor --exclude=node_modules . ) \
    | run_with_timeout 300 docker run --rm -i --network none "$image" \
        sh -c 'mkdir -p /s && cd /s && tar -xf - && printf "%s\n" "$1" > /tmp/.drupilot-lint.sh && sh /tmp/.drupilot-lint.sh .' \
        sh "$(cat "$script")" > "$out" 2> "$err" || st="error"
  printf '%s' "$st"
  return 0
}

# php_version_id X.Y -> PHP's PHP_VERSION_ID of a minor (8.1 -> 80100), as
# PHPStan's phpVersion takes it; nothing (return 1) when X.Y is not a minor.
php_version_id() {
  local v="${1:-}"
  [[ "$v" =~ ^([0-9])\.([0-9])$ ]] || return 1
  printf '%s\n' "$((BASH_REMATCH[1] * 10000 + BASH_REMATCH[2] * 100))"
}

# phpstan_profile_block PROFILE -> phpstan.neon v3's {{PHPSTAN_PROFILE_BLOCK}}
# (ADR 0020, 03-R8), lines under `parameters:`. compat (Phase 1): none of
# phpstan-drupal's opinion rules, which ask for changes no Drupal version
# requires (dependency injection, test class names, @internal parents).
# refactor (Phase 2): every rule as phpstan-drupal ships it. The rule names
# are those of phpstan-drupal 2.2's extension.neon. Its bleedingEdge
# deprecated-hook flags stay off: in 2.2 they only load the *.api.php files,
# no registered rule reads them (lab, ADR 0020).
phpstan_profile_block() {
  local p="${1:-compat}"
  case "$p" in compat|refactor) ;; *) return 1;; esac
  printf '\n  # Profile %s (ADR 0020).\n' "$p"
  if [[ "$p" == "compat" ]]; then
    printf '  # phpstan-drupal'"'"'s opinion rules are off: a minimal port makes no change\n'
    printf '  # they ask for.\n'
    printf '  drupal:\n    rules:\n'
    printf '      globalDrupalDependencyInjectionRule: false\n'
    printf '      entityStorageDirectInjectionRule: false\n'
    printf '      testClassSuffixNameRule: false\n'
    printf '      classExtendsInternalClassRule: false\n'
  else
    printf '  # Every phpstan-drupal rule as it ships.\n'
  fi
  return 0
}

# The PHPStan findings no Drupal version requires a change for, so a worklist
# item made only of them never blocks a port (classify.sh): new static() (how
# core writes create(); new self() there breaks subclasses), phpstan-drupal's
# opinion rules the compat profile turns off (a site without drupilot's
# phpstan.neon runs them: the 1.1 site test), and PHPDoc tags PHP never reads.
# shellcheck disable=SC2034  # read by scripts/ai/classify.sh
PHPSTAN_ADVISORY_RULES_ERE='^(new\.static|globalDrupalDependencyInjection\..+|drupal\.entityStorage(DirectInjection|PropertyAssignment)|nonAbstractTestClass\.NameNoSuffixTest|classExtendsInternalClass\..+|varTag\..+|phpDoc\..+|phpDocSee\..+|parameter\.notFound)$'

# phpstan_cache_key PLAN [MIN MAX] -> the first 12 hex digits of the plan's
# hash (upgrade_plan_hash's form: meta excluded), the directory of
# phpstan.neon's result cache under .phpstan-cache/. A fallback plan carries no
# PHP range, so MIN and MAX join its hash.
phpstan_cache_key() {
  local plan="${1:-}" h
  [[ -n "$plan" ]] || return 1
  h="$(printf '%s' "$plan" | jq -c --arg lo "${2:-}" --arg hi "${3:-}" \
        'if .php.phpstan_phpversion then . else . + {phpstan_range: [$lo, $hi]} end' 2> /dev/null \
        | canon_json_hashable | json_hash)"
  h="${h#sha256:}"
  [[ ${#h} -ge 12 ]] || return 1
  printf '%s\n' "${h:0:12}"
}

# rector_config_floor FILE -> the floor a rendered rector.php targets (8.1 from
# its ->withPhpVersion(PhpVersion::PHP_81)); nothing when it has none.
rector_config_floor() {
  sed -n 's/.*->withPhpVersion(PhpVersion::PHP_\([0-9]\)\([0-9]\)).*/\1.\2/p' "${1:-}" 2>/dev/null | sed -n '1p'
  return 0
}

# rector_config_missing_paths ROOT FILE -> the relative literal paths of the
# withPaths([...]) list of a Rector config FILE that do not exist under ROOT,
# one per line (Rector stops on such a path). Comments (/* */ blocks, also over
# several lines, and // or # to the end of a line) are ignored; a variable
# ($paths['x']), an absolute path (it may be the container's), a __DIR__ path
# and a wildcard are not checked; only the first list after the first
# ->withPaths([ outside a comment is read. A heuristic that only feeds a
# warning. Read-only; prints nothing when FILE is missing.
rector_config_missing_paths() {
  local root="${1:-}" f="${2:-}" p list
  [[ -f "$f" ]] || return 0
  # shellcheck disable=SC2016  # awk program, not a shell expansion
  list="$(awk -v q="'" '
    {
      l = $0
      if (inc) { if (!match(l, /\*\//)) next; l = substr(l, RSTART + RLENGTH); inc = 0 }
      gsub(/\/\*([^*]|\*+[^*\/])*\*+\//, "", l)
      if (match(l, /\/\*/)) { l = substr(l, 1, RSTART - 1); inc = 1 }
      sub(/^[ \t]*\*.*/, "", l)
      sub(/(^|[ \t,(\[])(\/\/|#).*$/, "", l)
      gsub(/\$[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])*/, "", l)
      if (!on) { if (!match(l, /->withPaths\(\[/)) next; on = 1; l = substr(l, RSTART + RLENGTH) }
      last = 0
      if (match(l, /\]/)) { l = substr(l, 1, RSTART - 1); last = 1 }
      gsub("__DIR__[ \t]*[.][ \t]*(" q "[^" q "]*" q "|\"[^\"]*\")", "", l)
      while (match(l, q "[^" q "]*" q "|\"[^\"]*\"")) { print substr(l, RSTART + 1, RLENGTH - 2); l = substr(l, RSTART + RLENGTH) }
      if (last) exit
    }' "$f" 2> /dev/null || true)"
  while IFS= read -r p; do
    [[ -n "$p" && "$p" != /* && "$p" != *[*?[]* ]] || continue
    [[ -e "$root/$p" ]] || printf '%s\n' "$p"
  done <<EOF
$list
EOF
  return 0
}

# rector_config_pristine TEMPLATE FILE -> 0 when FILE is exactly what TEMPLATE
# renders for FILE's own floor and subject path (a template-4 rector.php, or
# a template-1 rector-compat.php, whose only token is the subject: its
# withPhpVersion is the rules' own and the floor tokens are ignored): a drupilot
# render nobody edited, which may be regenerated when its inputs change. A
# hand edit, another template generation or a file of the developer's own -> 1.
# A template-5 or -6 rector.php, or a template-2 rector-compat.php, never
# matches (their sets, skips, BC block, polyfills and compat rules come from
# the plan): the sha256 kept in the lock recognizes it (render_sha_matches).
rector_config_pristine() {
  local tpl="${1:-}" f="${2:-}" fl sp rc=1
  [[ -f "$tpl" && -f "$f" ]] || return 1
  fl="$(rector_config_floor "$f")"
  [[ -n "$fl" ]] || return 1
  # shellcheck disable=SC2016  # awk program, not a shell expansion
  sp="$(awk -v q="'" '/->withPaths\(\[/ { if ((getline l) > 0) { sub("^[[:space:]]*" q, "", l); sub(q ",[[:space:]]*$", "", l); print l }; exit }' "$f" 2>/dev/null || true)"
  [[ -n "$sp" ]] || return 1
  # Rendered to STDOUT and compared through a pipe: no temp file, whatever
  # TMPDIR holds (pipefail makes a failed render a mismatch).
  # shellcheck disable=SC2046  # one KEY=VALUE word per line, no spaces in them
  if ( set -o pipefail; render_template "$tpl" - "SUBJECT_PATH=$sp" $(rector_floor_tokens "$fl") 2>/dev/null \
       | cmp -s - "$f" ); then  # sigpipe-ok: any failure is a mismatch, the render's stderr is discarded
    rc=0
  fi
  return "$rc"
}

# phpstan_extension_config_problem <project_dir> -> checks the
# phpstan/extension-installer GeneratedConfig.php of a Composer project (a
# test-bed or a core-matrix reference core). Prints a one-line reason on STDOUT
# and returns 1 when it is broken: an extension include that does not resolve
# (PHPStan resolves `relative_install_path` from the file's directory, then the
# absolute `install_path`), or an installed `phpstan-extension` package the file
# does not list (e.g. the stub the package ships, left in place when another
# Composer's plugin ran instead). Returns 0, printing nothing, when the file is
# sound or the project has no extension-installer. Host-side and read-only.
phpstan_extension_config_problem() {
  local d="${1:-}" src gc listed missing name mount=""
  src="$d/vendor/phpstan/extension-installer/src"
  gc="$src/GeneratedConfig.php"
  [[ -d "$src" ]] || return 0
  if [[ ! -f "$gc" ]]; then printf 'vendor/phpstan/extension-installer/src/GeneratedConfig.php is missing'; return 1; fi
  mount="$(cd "$d" 2>/dev/null && pwd || true)"
  while [[ -n "$mount" && "$mount" != "/" && ! -f "$mount/.ddev/config.yaml" ]]; do mount="$(dirname "$mount")"; done
  [[ "$mount" == "/" ]] && mount=""
  # Each extension entry -> "name<TAB>relative_install_path<TAB>install_path<TAB>include".
  missing="$(awk '
    function val(s,   i) { i = index(s, "=>"); s = substr(s, i + 2); gsub(/^[ \t]*\047|\047,?[ \t]*$/, "", s); return s }
    /^  \047[^\047]+\047 => *$/ { name = $0; sub(/^  \047/, "", name); sub(/\047.*$/, "", name); rel = ""; abs = ""; next }
    name != "" && /\047relative_install_path\047 =>/ { rel = val($0); next }
    name != "" && /\047install_path\047 =>/ { abs = val($0); next }
    name != "" && /^        [0-9]+ => \047/ { printf "%s\t%s\t%s\t%s\n", name, rel, abs, val($0); next }
  ' "$gc" 2>/dev/null | while IFS="$(printf '\t')" read -r name rel abs inc; do
      [[ -n "$inc" ]] || continue
      if [[ -n "$rel" && -f "$src/$rel/$inc" ]]; then continue; fi
      # install_path is a container path (/var/www/html/...): map it to the
      # host through the DDEV project that mounts it.
      case "$abs" in /var/www/html/*) [[ -n "$mount" ]] && abs="$mount/${abs#/var/www/html/}";; esac
      [[ -n "$abs" && -f "$abs/$inc" ]] && continue
      printf '%s (%s)\n' "$name" "$inc"
    done | sed -n '1,3p' | tr '\n' ' ' || true)"
  if [[ -n "$missing" ]]; then
    printf 'it points to extension files that do not exist: %s' "$missing"
    return 1
  fi
  if have_cmd jq && [[ -f "$d/vendor/composer/installed.json" ]]; then
    listed="$(grep -oE "^  '[^']+' =>" "$gc" 2>/dev/null | sed -E "s/^  '//; s/' =>\$//" || true)"
    while IFS= read -r name; do
      [[ -n "$name" ]] || continue
      if ! printf '%s\n' "$listed" | grep_q -xF "$name"; then
        printf 'it does not list the installed PHPStan extension %s' "$name"
        return 1
      fi
    done < <(jq -r '(if type == "object" then (.packages // []) else . end)[] | select(.type == "phpstan-extension") | .name' "$d/vendor/composer/installed.json" 2>/dev/null || true)
  fi
  return 0
}

# core_dev_requirement [root] -> the Composer requirement for drupal/core-dev
# (PHPUnit + the Drupal test dependencies) MATCHING the installed core, so the
# test toolchain never drifts from core:
#   11.4.8        -> drupal/core-dev:~11.4.8   (same minor, >= that patch)
#   11.2.0-rc1    -> drupal/core-dev:11.2.0-rc1 (pre-release: exact)
#   11.x-dev      -> drupal/core-dev:11.x-dev   (dev branch: exact)
#   unknown       -> drupal/core-dev:<resolve_drupal_target> (e.g. ^11)
# The package name comes from config .packages.core_dev (default drupal/core-dev).
# On a core whose toolchain cell lists test_packages (cell 10: drupal/core-dev
# 10 requires PHPStan 1 and Coder 8, which drupal-rector 1.x excludes), those
# requirements instead, space-separated: `composer require --dev` takes either.
core_dev_requirement() {
  local r="${1:-$(find_drupal_root 2>/dev/null || true)}" v pkg tp
  pkg="$(config_json '.packages.core_dev' 'drupal/core-dev')"
  pkg="${pkg%%:*}"; [[ -n "$pkg" ]] || pkg="drupal/core-dev"
  v="$(drupal_core_version "$r")"
  tp="$(toolchain_test_packages "$(target_toolchain_cell "${v:-$(resolve_target_major)}")")"
  if [[ -n "$tp" ]]; then printf '%s' "$tp"; return 0; fi
  if [[ "$v" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    printf '%s:~%s' "$pkg" "$v"
  elif [[ -n "$v" ]]; then
    printf '%s:%s' "$pkg" "$v"
  else
    printf '%s:%s' "$pkg" "$(resolve_drupal_target)"
  fi
  return 0
}

# toolchain_test_packages CELL -> the cell's test_packages as Composer
# requirements on one line ("phpunit/phpunit:^9.6.34 behat/mink:^1.11 ..."),
# nothing for a cell whose beds require drupal/core-dev.
toolchain_test_packages() {
  local f; f="$(toolchain_reference_file)"
  [[ -n "${1:-}" && -r "$f" ]] && have_cmd jq || return 0
  jq -r --arg c "$1" '(.cells[$c].test_packages // {}) | to_entries | map("\(.key):\(.value)") | join(" ")' "$f" 2> /dev/null || true
  return 0
}

# phpunit_available [root] -> 0 when vendor/bin/phpunit exists for the project,
# checked through drupal_runner (inside the container when DDEV is up), so a
# mutagen-synced or container-only vendor is seen exactly as PHPUnit would be.
phpunit_available() {
  local r="${1:-$(find_drupal_root 2>/dev/null || true)}" runner
  [[ -n "$r" ]] || return 1
  runner="$(drupal_runner "$r")"
  if [[ -n "$runner" ]]; then
    # shellcheck disable=SC2086  # intentional word-split: runner is a command prefix.
    ( cd "$r" && $runner test -f vendor/bin/phpunit ) >/dev/null 2>&1
  else
    [[ -f "$r/vendor/bin/phpunit" ]]
  fi
}

# ---------------------------------------------------------------------------
# Toolchain health: the known-good reference set + Rector crash detection
# ---------------------------------------------------------------------------
# config/toolchain-reference.json is the KNOWN-GOOD dev-toolchain matrix shipped
# with the plugin: one cell per Drupal major family (.cells["11"], ["12"], ...),
# each an exact set verified together end to end (install + a Rector dry-run and
# apply + PHPStan), plus the single set drupilot 0.9 shipped (.legacy_v1).
# install-toolchain.sh pins a test-bed to its cell when the project has no lock
# yet (deterministic mode), so a fresh test-bed created after a broken upstream
# release still gets a set that works. Only a verified cell is pinned.

# toolchain_reference_file -> path to the shipped reference matrix.
toolchain_reference_file() { printf '%s/config/toolchain-reference.json' "$(plugin_root)"; }

# toolchain_lock_cell <root> -> the cell the root's lock records
# (.toolchain_cell); "legacy_v1" for a lock drupilot 0.9 created (no .schema;
# it pins rector/rector, which only install-toolchain.sh installs, and records
# no cell); nothing otherwise. Reads the lock without creating drupilot's data
# dir.
toolchain_lock_cell() {
  local lf
  [[ -n "${1:-}" ]] && have_cmd jq || return 0
  lf="$(lock_path "$1")"
  [[ -r "$lf" ]] || return 0
  jq -r 'if (.toolchain_cell // "") != "" then .toolchain_cell
         elif (.schema // 0) == 0 and ((.toolchain // {})["rector/rector"] // "") != "" then "legacy_v1"
         else "" end' "$lf" 2> /dev/null || true
  return 0
}

# toolchain_cell_for <root> [fresh] -> the toolchain cell of a test-bed: the
# cell its lock records (toolchain_lock_cell: a 0.9 lock keeps 0.9's set,
# legacy_v1, until it is refreshed); else, and always with a second argument
# (a refresh), the cell config/targets/<major>.json names for the installed
# core's minor (target_toolchain_cell: 11.5 for 11.5 and later, 11 below);
# else "11". A lock's answer that no longer fits the installed
# core's cell (the root was rebuilt on another major) gives way to the core's.
# Reads the lock without creating drupilot's data dir.
toolchain_cell_for() {
  local r="${1:-}" c="" core_cell=""
  if [[ -n "$r" ]]; then core_cell="$(target_toolchain_cell "$(drupal_core_version "$r")")"; fi
  if [[ -n "$r" && -z "${2:-}" ]]; then
    c="$(toolchain_lock_cell "$r")"
    # legacy_v1 is 0.9's Drupal 11 set.
    if [[ -n "$c" && -n "$core_cell" ]]; then
      if [[ "$c" == "legacy_v1" && "$core_cell" != "11" ]] || [[ "$c" != "legacy_v1" && "$c" != "$core_cell" ]]; then c=""; fi
    fi
  fi
  printf '%s' "${c:-${core_cell:-11}}"
  return 0
}

# toolchain_cell_verified <cell> -> 0 when the cell holds a verified set
# (legacy_v1 always does: drupilot 0.9 verified it).
toolchain_cell_verified() {
  local f; f="$(toolchain_reference_file)"
  [[ "${1:-}" == "legacy_v1" ]] && return 0
  [[ -r "$f" ]] && have_cmd jq || return 1
  jq -e --arg c "${1:-}" '.cells[$c].verified == true' "$f" > /dev/null 2>&1
}

# toolchain_reference_set [cell] -> the cell's pins as one JSON object
# ({package: version}; a null pin is left out), {} for an unverified or unknown
# cell. Default cell: 11.
toolchain_reference_set() {
  local f; f="$(toolchain_reference_file)"
  [[ -r "$f" ]] && have_cmd jq || { printf '{}'; return 0; }
  jq -c --arg c "${1:-11}" '(if $c == "legacy_v1" then .legacy_v1 else (.cells[$c] | select(.verified == true)) end
      | .toolchain // {}) // {} | with_entries(select(.value != null))' "$f" 2>/dev/null || printf '{}'
  return 0
}

# toolchain_reference_version <package> [cell] -> the known-good exact version
# of a Composer package in that cell (e.g. rector/rector -> 2.6.1 in cell 11),
# or nothing when the cell does not pin it or is not verified. Never fatal.
toolchain_reference_version() {
  local f; f="$(toolchain_reference_file)"
  [[ -r "$f" ]] && have_cmd jq || return 0
  jq -r --arg n "${1:-}" --arg c "${2:-11}" '(if $c == "legacy_v1" then .legacy_v1 else (.cells[$c] | select(.verified == true)) end
      | .toolchain[$n]) // empty' "$f" 2>/dev/null || true
  return 0
}

# toolchain_cell_core_install CELL -> how a test-bed of a verified CELL
# installs drupal/core: "source" when the cell says so (Drupal 12: the core
# dist export-ignores its tests, ADR 0004), else "dist" (Composer's default,
# also for an unverified or unknown cell).
toolchain_cell_core_install() {
  local f; f="$(toolchain_reference_file)"
  [[ -r "$f" ]] && have_cmd jq || { printf 'dist'; return 0; }
  jq -r --arg c "${1:-}" '(.cells[$c] | select(.verified == true) | .core_install) // "dist"' "$f" 2>/dev/null || printf 'dist'
  return 0
}

# toolchain_cell_without_drush CELL -> 0 when a verified CELL pins
# drush/drush to null: no drush release installs on that major (Drupal 12,
# ADR 0004), so its test-bed requires none.
toolchain_cell_without_drush() {
  local f; f="$(toolchain_reference_file)"
  [[ -r "$f" ]] && have_cmd jq || return 1
  jq -e --arg c "${1:-}" '.cells[$c] | select(.verified == true) | .toolchain
    | has("drush/drush") and .["drush/drush"] == null' "$f" > /dev/null 2>&1
}

# toolchain_reference_require_cmd [cell] -> the exact command that installs the
# cell's set (Rector + PHPStan core packages), printed for remediation
# messages. Empty when the reference is unreadable or the cell is not verified.
toolchain_reference_require_cmd() {
  local f specs; f="$(toolchain_reference_file)"
  [[ -r "$f" ]] && have_cmd jq || return 0
  specs="$(jq -r --argjson t "$(toolchain_reference_set "${1:-11}")" '(.remediation_packages // []) as $p
                  | [$p[] | select($t[.] != null) | "\(.):\($t[.])"] | join(" ")' "$f" 2>/dev/null || true)"
  [[ -n "$specs" ]] && printf 'ddev composer require --dev -W %s' "$specs"
  return 0
}

# lenient_packages [root] -> the packages mglaman/composer-drupal-lenient lets
# install on ROOT despite their drupal/core constraint, as a compact JSON
# array: ROOT/composer.json extra.drupal-lenient.allowed-list, sorted, or ["*"]
# with allow-all; [] when there is none (or no jq). Read from the bed's own
# composer.json, so it is what is in effect, whoever set it. Every test record
# carries it as lenient[] (AR-28): such a dependency was installed on the
# test-bed only, so a green suite does not show it supports the target core.
lenient_packages() {
  local r="${1:-${DRUPILOT_PROJECT_DIR:-$PWD}}" v=""
  if [[ -r "$r/composer.json" ]] && have_cmd jq; then
    v="$(jq -c '((.extra // {})["drupal-lenient"] // {}) as $l
      | if ($l | type) != "object" then []
        # composer-drupal-lenient tests allow-all by PHP truthiness ("true" too).
        elif ($l["allow-all"] // false) as $a | ($a != false and $a != null and $a != 0 and $a != ""
              and $a != "0" and $a != [] and $a != {}) then ["*"]
        else [($l["allowed-list"] // [])[]? | strings] | unique end' "$r/composer.json" 2> /dev/null || true)"
  fi
  [[ -n "$v" ]] || v='[]'
  printf '%s' "$v"
  return 0
}

# installed_package_version <root> <package> -> the version composer.lock
# records for <package> (packages + packages-dev), or nothing.
installed_package_version() {
  local r="${1:-}" n="${2:-}"
  [[ -n "$r" && -f "$r/composer.lock" ]] && have_cmd jq || return 0
  jq -r --arg n "$n" '((.packages // []) + (."packages-dev" // []))
         | map(select(.name == $n)) | (.[0].version // empty)' "$r/composer.lock" 2>/dev/null \
    | sed 's/^v//' || true
  return 0
}

# rector_output_ok <exit_code> <raw_output> -> 0 when a `rector process` run
# finished normally, 1 when it crashed or reported errors. Rector exits 0 (no
# change / applied) or 2 (dry-run found changes) and always ends with an
# "[OK] ..." line; a configuration error ("[ERROR] Could not detect twig set."),
# per-file processing errors (exit 1) or a PHP fatal (exit 255) do not. Both the
# exit code AND the [OK] marker are required, so neither a wrapper that loses the
# exit code nor a crash after partial output can pass as "no changes".
rector_output_ok() {
  local rc="${1:-1}" raw="${2:-}"
  case "$rc" in 0|2) ;; *) return 1;; esac
  printf '%s\n' "$raw" | grep_q -E '^[[:space:]]*\[OK\][[:space:]]' || return 1
  return 0
}

# rector_applied_rules <raw_output> -> the " * SomeRector" lines of Rector's
# "Applied rules:" blocks, without the bullet, one per line (once per changed
# file, as Rector prints them). Only inside those blocks: Rector also bullets
# the rules of a "[WARNING] This skipped rule is never registered" notice, and
# those were never applied. Never fails.
rector_applied_rules() {
  printf '%s\n' "${1:-}" | awk '
    /^Applied rules:[[:space:]]*$/ { inb = 1; next }
    inb && /^ \* [A-Za-z0-9_\\]+Rector[[:space:]]*$/ { sub(/^ \* /, ""); sub(/[[:space:]]+$/, ""); print; next }
    { inb = 0 }'
  return 0
}

# rector_json_ok <rc> <json> -> 0 when a Rector run with --output-format=json
# finished normally: exit 0 or 2 (a dry-run with changes) and one JSON report
# with totals and no error. Rector 2.x reports a per-file system error as
# totals.errors > 0 with exit 1, and a broken config as {"fatal_errors": [...]}
# (verified on 2.6.1 in lab L-M4); output that is not JSON is a crash too.
rector_json_ok() {
  [[ "${1:-}" == "0" || "${1:-}" == "2" ]] || return 1
  printf '%s' "${2:-}" | jq -e -s 'length == 1 and (.[0] | type == "object" and (.totals | type) == "object"
    and (.totals.errors // 0) == 0 and ((.fatal_errors // []) | length) == 0)' > /dev/null 2>&1
}

# rector_json_error <json> [stderr] -> at most 8 lines saying why a Rector run
# failed: its fatal errors, its file errors ("message (file:line)", sorted by
# file, line and message: Rector reports them in the order its parallel jobs
# end) — from the
# report, or from its last line when something printed text before it (a rule
# file without "<?php" is echoed by PHP) —, else the last non-empty lines of
# its STDERR, else of its STDOUT.
rector_json_error() {
  local out="" prog='((.fatal_errors // [])[]), ((.errors // []) | sort_by([(.file // ""), (.line // 0), (.message // "")])[] | "\(.message) (\(.file // "?")\(if .line then ":\(.line)" else "" end))")'
  out="$(printf '%s' "${1:-}" | jq -r "$prog" 2> /dev/null | sed -n '1,8p' || true)"
  [[ -n "$out" ]] || out="$(printf '%s\n' "${1:-}" | awk 'NF { l = $0 } END { print l }' | jq -r "$prog" 2> /dev/null | sed -n '1,8p' || true)"
  [[ -n "$out" ]] || out="$(printf '%s\n' "${2:-}" | awk '{ gsub(/\033\[[0-9;]*[A-Za-z]/, "") } /[^[:space:]]/' | tail -n 8 || true)"
  [[ -n "$out" ]] || out="$(printf '%s\n' "${1:-}" | grep -v '^[[:space:]]*$' | tail -n 8 || true)"
  printf '%s\n' "${out:-Rector failed without a message}"
  return 0
}

# rector_json_files <json> -> the files a Rector JSON report changed (or would
# change: its file_diffs), sorted, one per line.
rector_json_files() {
  printf '%s' "${1:-}" | jq -r '[(.file_diffs // [])[] | .file] | unique | .[]' 2> /dev/null || true
  return 0
}

# rector_json_drop_idle <json> -> the Rector JSON report without the rules it
# lists as applied to a file they did not change. Rector counts a rule as
# applied when it returns a node, and drupal-rector's
# ProtectedStaticModulesPropertyRector (1.3.1, the only one) returns every
# `$modules` property, public or not: it was credited with changes in every
# test of a module, and hid what a person must do in the same class. It is kept
# when a changed line of the diff has the property, or when it is the only
# rule listed (a diff is never left without its rule). Anything that is not
# such a report is printed as it is.
rector_json_drop_idle() {
  local out
  out="$(printf '%s' "${1:-}" | jq -c 'if (type == "object" and (.file_diffs | type) == "array") then
      .file_diffs |= map(. as $d
        | if ((.applied_rectors | type) == "array" and (.applied_rectors | length) > 1
              and ((.diff // "") | split("\n") | any(test("^[-+][^-+].*static +[^=;]*\\$modules")) | not))
          then .applied_rectors |= map(select(endswith("\\ProtectedStaticModulesPropertyRector") | not))
          else . end
        | if (.applied_rectors | type) == "array" and (.applied_rectors | length) == 0 then $d else . end)
    else . end' 2> /dev/null || true)"
  if [[ -n "$out" ]]; then printf '%s' "$out"; else printf '%s' "${1:-}"; fi
  return 0
}

# rector_json_rule_hits <json> -> {Rule: files} from a Rector JSON report: the
# short names of each file's applied_rectors, counted once per file. {} when
# none or not JSON.
rector_json_rule_hits() {
  local out
  out="$(printf '%s' "${1:-}" | jq -c '[(.file_diffs // [])[] | {file, r: ((.applied_rectors // []) | map(split("\\") | last) | unique)[]}]
    | group_by(.r) | map({key: .[0].r, value: length}) | from_entries' 2> /dev/null || true)"
  [[ -n "$out" ]] || out='{}'
  printf '%s' "$out"
  return 0
}

# tool_provenance <root> <runner> <package> -> {runner: "ddev"|"host",
# php_version, tool_version} (DET-1, AR-13): where a tool ran, on which PHP, at
# which installed version (composer.lock). Values that cannot be read are null.
tool_provenance() {
  local root="${1:-}" runner="${2:-}" pkg="${3:-}" php="" ver="" kind="host"
  [[ -n "$runner" ]] && kind="ddev"
  # shellcheck disable=SC2086  # intentional word-split: runner is a command prefix.
  php="$( (cd "$root" 2> /dev/null && $runner php -r 'echo PHP_VERSION;' < /dev/null) 2> /dev/null | tr -d '\r' || true)"
  [[ "$php" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]] || php=""
  [[ -n "$pkg" ]] && ver="$(installed_package_version "$root" "$pkg" | sed 's/^v//')"
  jq -n -c --arg r "$kind" --arg p "$php" --arg v "$ver" \
    '{runner: $r, php_version: (if $p == "" then null else $p end), tool_version: (if $v == "" then null else $v end)}'
  return 0
}

# det1_tool_mismatch <root> <package>... -> in deterministic mode, prints the
# first package whose installed version (composer.lock) differs from the one
# the root's lock pins, as "PKG installed INSTALLED, the lock pins PINNED", and
# returns 1 (restore the pins with install-toolchain.sh --dir ROOT, or accept
# the installed versions with lock-sync.sh --dir ROOT); returns 0 (silent)
# when they agree, when either side is unknown,
# or with DRUPILOT_DETERMINISTIC=false (DET-1). A leading "v" is ignored.
det1_tool_mismatch() {
  local root="${1:-}" pkg pin inst; shift || true
  deterministic_mode || return 0
  for pkg in "$@"; do
    pin="$(DRUPILOT_PROJECT_DIR="$root" lock_get ".toolchain.\"$pkg\"" "" | sed 's/^v//')"
    inst="$(installed_package_version "$root" "$pkg" | sed 's/^v//')"
    if [[ -n "$pin" && -n "$inst" && "$pin" != "$inst" ]]; then
      printf '%s installed %s, the lock pins %s' "$pkg" "$inst" "$pin"
      return 1
    fi
  done
  return 0
}

# det1_message <root> <tool> <package>... -> the DET-1 refusal for a tool about
# to run, or nothing when it may run (det1_unplanned_host, det1_tool_mismatch):
# the reason and what to do.
det1_message() {
  local root="${1:-}" tool="${2:-}" m; shift 2 || true
  if det1_unplanned_host "$root" "${DET1_RUNNER:-}"; then
    printf "DET-1: %s has a DDEV project but DDEV is not running, so %s would run on the host: start it ('ddev start'), or set DRUPILOT_DETERMINISTIC=false to accept the host run." "$root" "$tool"
  elif ! m="$(det1_tool_mismatch "$root" "$@")"; then
    printf 'DET-1: %s. Restore the pins (bash "%s/scripts/env/install-toolchain.sh" --dir "%s"), accept the installed versions (bash "%s/scripts/env/lock-sync.sh" --dir "%s"), or set DRUPILOT_DETERMINISTIC=false.' \
      "$m" "$(plugin_root)" "$root" "$(plugin_root)" "$root"
  fi
  return 0
}

# det1_unplanned_host <root> <runner> -> 0 when, in deterministic mode, a tool
# is about to run on the host although the root has a DDEV project and the
# ddev CLI is there (DDEV could not start): an unplanned fallback DET-1
# forbids. A root without .ddev/, or a machine without ddev (the analyze
# profile is Docker-free), runs on the host by plan; its provenance says
# runner "host".
det1_unplanned_host() {
  deterministic_mode && [[ -z "${2:-}" && -f "${1:-}/.ddev/config.yaml" ]] && have_cmd ddev
}

# rector_error_excerpt <raw_output> -> the lines that explain a failed Rector run
# (at most 8), for logs and the --json "errors" payload. Diff hunks are skipped,
# so a module string such as 'Fatal error:' can never be mistaken for a crash.
# A boxed "[ERROR] ..." message wraps onto indented continuation lines (e.g.
# 'Expected an existing class name. Got:' + '"SomeRector"'); those are joined
# into the same excerpt line up to the closing blank line, so the offending
# class/rule name is kept. Falls back to the last non-empty lines when no known
# marker is found.
rector_error_excerpt() {
  local raw="${1:-}" out
  out="$(printf '%s\n' "$raw" | awk '
      function clean(s) { gsub(/\033\[[0-9;]*[A-Za-z]/, "", s); sub(/[[:space:]]+$/, "", s); sub(/^[[:space:]]+/, "", s); return s }
      function flush() { if (length(cur) > 0) print cur; cur = ""; inbox = 0 }
      /-+ begin diff -+/ { flush(); indiff = 1; next }
      /-+ end diff -+/   { indiff = 0; next }
      indiff { next }
      /\[ERROR\]/ { flush(); cur = clean($0); inbox = 1; next }
      inbox && /^[[:space:]]+[^[:space:]]/ && !/\[[A-Z]+\]/ { cur = cur " " clean($0); next }
      inbox { flush() }
      /Fatal error|Uncaught|Exception|Could not |not found|Failed to execute command/ {
        l = clean($0); if (length(l) > 0) print l
      }
      END { flush() }' | sed -n '1,8p')"
  if [[ -z "$out" ]]; then
    out="$(printf '%s\n' "$raw" | sed -e "s/$(printf '\033')\\[[0-9;]*[A-Za-z]//g" | grep -v '^[[:space:]]*$' | tail -n 5 || true)"
  fi
  printf '%s' "$out"
  return 0
}

# phpstan_crash_ere -> the POSIX ERE (match it case-insensitively) of the
# PHPStan messages that mean the report is incomplete, so a run that printed
# them never reads as clean or as its findings: an internal error, a parallel
# worker that died (its memory limit, a fatal, a segfault) or timed out, and
# "Result is incomplete because of severe errors". With a worker gone PHPStan
# drops that worker's file errors and still exits 1. The messages are
# PHPStan 2.x's (src/Parallel/ParallelAnalyser.php, src/Parallel/Process.php,
# src/Command/AnalyseCommand.php in phpstan.phar).
phpstan_crash_ere() {
  printf '%s' 'Internal error|Child process (error|timed out)|PHPStan process crashed|Result is incomplete'
  return 0
}

# toolchain_diagnostics <root> [cell] -> log (STDERR) the installed vs known-good
# versions of the Rector/PHPStan packages and the exact remediation command.
# Used after a failed smoke test and by run-rector.sh after a Rector crash.
toolchain_diagnostics() {
  local r="${1:-}" f pkg inst ref cmd differs=0 cell="${2:-}" fix_cell
  f="$(toolchain_reference_file)"
  [[ -n "$cell" ]] || cell="$(toolchain_cell_for "$r")"
  if ! toolchain_cell_verified "$cell"; then
    log_plain "   Toolchain cell $cell has no verified set yet ($(basename "$f")): there is no known-good"
    log_plain "   version to compare with. Check its known_broken combinations, or the Rector config."
    return 0
  fi
  log_plain "   Installed vs known-good toolchain ($(basename "$f"), cell $cell):"
  for pkg in rector/rector palantirnet/drupal-rector phpstan/phpstan mglaman/phpstan-drupal; do
    inst="$(installed_package_version "$r" "$pkg")"
    ref="$(toolchain_reference_version "$pkg" "$cell")"
    [[ -n "$ref" && "$inst" != "$ref" ]] && differs=1
    log_plain "     $(printf '%-28s' "$pkg") installed: ${inst:-?}   known-good: ${ref:-?}"
  done
  if [[ "$differs" == "0" ]]; then
    log_plain "   The installed toolchain matches the known-good set, so look at the Rector config"
    log_plain "   (rector.php; regenerate it with render-templates.sh --only rector --force) or the error above."
    return 0
  fi
  # The fix installs the cell --source reference installs: for a 0.9 lock,
  # the refreshed cell, not legacy_v1.
  fix_cell="$cell"; [[ "$cell" == "legacy_v1" ]] && fix_cell="$(toolchain_cell_for "$r" fresh)"
  cmd="$(toolchain_reference_require_cmd "$fix_cell")"
  if [[ -n "$cmd" ]]; then
    [[ "$fix_cell" == "$cell" ]] || log_plain "   This project's lock was written by drupilot 0.9 (legacy_v1); the fix refreshes it to cell $fix_cell."
    log_plain "   Fix: reinstall the known-good set (from the Drupal root):"
    log_plain "     bash \"$(plugin_root)/scripts/env/install-toolchain.sh\" --dir \"$r\" --source reference"
    log_plain "   or by hand:  $cmd && bash \"$(plugin_root)/scripts/env/lock-sync.sh\" --dir \"$r\""
  fi
  return 0
}

# rector_smoke <root> -> run a trivial Rector dry-run (with the Drupal 10 set
# that drupal-rector loads at config time) plus `phpstan --version`, through
# drupal_runner, to prove the installed toolchain actually works. Scratch files
# go under <root>/.drupilot/rector-smoke.* (inside the project so the DDEV
# container sees them; removed afterwards). Prints the failure excerpt on STDOUT
# and returns 1 when broken; prints nothing and returns 0 when healthy.
rector_smoke() {
  local r="${1:-}" runner dir rel raw rc
  [[ -n "$r" && -d "$r" ]] || { printf 'rector_smoke: no Drupal root'; return 1; }
  if [[ ! -f "$r/vendor/bin/rector" ]]; then printf 'vendor/bin/rector is missing'; return 1; fi
  runner="$(drupal_runner "$r")"
  mkdir -p "$r/.drupilot" 2>/dev/null || true
  [[ -f "$r/.drupilot/.gitignore" ]] || printf '*\n' > "$r/.drupilot/.gitignore" 2>/dev/null || true
  dir="$(mktemp -d "$r/.drupilot/rector-smoke.XXXXXX" 2>/dev/null)" \
    || { printf 'rector_smoke: cannot create a scratch dir under %s/.drupilot' "$r"; return 1; }
  rel="${dir#"$r"/}"
  cat > "$dir/smoke.php" <<'PHP'
<?php

function drupilot_smoke(array $items): bool {
  return strpos('drupilot', 'pilot') !== FALSE && count($items) >= 0;
}
PHP
  cat > "$dir/rector.php" <<'PHP'
<?php

declare(strict_types=1);

use DrupalRector\Set\Drupal10SetList;
use Rector\Config\RectorConfig;

return RectorConfig::configure()
  ->withPaths([__DIR__ . '/smoke.php'])
  ->withSets([Drupal10SetList::DRUPAL_10])
  ->withPhpSets(php80: true);
PHP
  # `&& rc=0 || rc=$?` keeps a failing run from tripping the caller's `set -e`.
  # shellcheck disable=SC2086  # intentional word-split: runner is a command prefix.
  raw="$(cd "$r" && $runner vendor/bin/rector process --config "$rel/rector.php" --dry-run --no-progress-bar --clear-cache 2>&1)" \
    && rc=0 || rc=$?
  if ! rector_output_ok "$rc" "$raw"; then
    rm -rf "$dir" 2>/dev/null || true
    printf 'rector smoke dry-run failed (exit %s): %s' "$rc" "$(rector_error_excerpt "$raw")"
    return 1
  fi
  rm -rf "$dir" 2>/dev/null || true
  # shellcheck disable=SC2086  # intentional word-split: runner is a command prefix.
  raw="$(cd "$r" && $runner vendor/bin/phpstan --version 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" != "0" ]] || ! printf '%s' "$raw" | grep_q 'PHPStan'; then
    printf 'phpstan --version failed (exit %s): %s' "$rc" "$(printf '%s\n' "$raw" | tail -n 5)"
    return 1
  fi
  return 0
}

# phpunit_log_own_deprecations LOG MACHINE_NAME -> how many of the
# deprecations a PHPUnit log lists (each a block "N) file:line" and its
# message, up to the next block or the verdict) name the extension: its
# machine name as a word or a /<machine_name>/ path, the install smoke test's
# own lines (.drupilot/smoke/, drupilot_smoke) aside. 0 for a missing log.
phpunit_log_own_deprecations() {
  local log="${1:-}" mn="${2:-}"
  [[ -r "$log" && -n "$mn" ]] || { printf '0\n'; return 0; }
  AWKV_mn="$mn" AWKV_p="/$mn/" awk '
    BEGIN { mn = ENVIRON["AWKV_mn"]; p = ENVIRON["AWKV_p"]; re = "(^|[^a-z0-9_])" mn "([^a-z0-9_]|$)" }
    function names(l) { return index(l, "/.drupilot/smoke/") == 0 && index(l, "drupilot_smoke") == 0 && (l ~ re || index(l, p) > 0) }
    /^[0-9]+\) / { if (blk != "" && hit) n++; blk = $0; hit = names($0); next }
    blk != "" { if (names($0)) hit = 1; if ($0 ~ /^(OK|FAILURES|ERRORS|Tests:)/) { if (hit) n++; blk = ""; hit = 0 } }
    END { if (blk != "" && hit) n++; print n + 0 }' "$log" 2> /dev/null || printf '0\n'
  return 0
}

# toolchain_origin_file ROOT -> <ROOT's state dir>/toolchain-origin.json: what
# a site's composer.json had before drupilot installed its toolchain there
# (written by toolchain_origin_snapshot, read by remove-toolchain.sh).
toolchain_origin_file() {
  printf '%s/toolchain-origin.json' "$(project_state_path "${1:-$PWD}")"
}

# toolchain_origin_snapshot ROOT -> keep ROOT's composer.json require-dev and
# config.allow-plugins as they are, once: on your own site, before
# install-toolchain.sh adds the dev toolchain, so remove-toolchain.sh can take
# out exactly what drupilot added. An existing snapshot is never overwritten.
# Never fails.
toolchain_origin_snapshot() {
  local root="${1:-}" f
  [[ -n "$root" && -f "$root/composer.json" ]] && have_cmd jq || return 0
  f="$(toolchain_origin_file "$root")"
  [[ -f "$f" ]] && return 0
  mkdir -p "$(dirname "$f")" 2> /dev/null || return 0
  jq --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{schema: 1, require_dev: (."require-dev" // {}), allow_plugins: (.config["allow-plugins"] // null), meta: {at: $at}}' \
    "$root/composer.json" > "$f.tmp.$$" 2> /dev/null && mv -f "$f.tmp.$$" "$f" || rm -f "$f.tmp.$$"
  return 0
}

# toolchain_package_names -> the Composer packages drupilot's toolchain installs
# (config/defaults.json .packages but drush, which is a regular require of the
# test-bed), one per line.
toolchain_package_names() {
  jq -r '.packages // {} | to_entries[] | select(.key != "drush") | .value | split(":")[0]' \
    "$(plugin_root)/config/defaults.json" 2> /dev/null || true
  return 0
}

# testbed_allow_advisories ROOT [new] -> on a test-bed drupilot built (or, with
# `new`, one it is building), let Composer resolve versions that have a
# security advisory (config audit.block-insecure false, once, with a warning).
# Composer 2.9 and later refuses them, and one advisory on a package that
# drupal/core-recommended pins exactly then stops every later
# `composer require`, drupilot's own toolchain included. A test-bed is
# throwaway and never served; on any other root this changes nothing.
testbed_allow_advisories() {
  local root="${1:-}"
  [[ -n "$root" && -f "$root/composer.json" ]] && have_cmd jq || return 0
  [[ "${2:-}" == "new" || "$(testbed_kind "$root")" != "none" ]] || return 0
  [[ "$(jq -c '.config.audit["block-insecure"]' "$root/composer.json" 2> /dev/null || true)" != "false" ]] || return 0
  if ( cd "$root" && ddev composer config --no-plugins audit.block-insecure false > /dev/null 2>&1 < /dev/null ); then
    log_warn "Test-bed only: Composer may install versions with a security advisory here (config audit.block-insecure false), so an advisory on a package core pins does not stop the port. Never serve this test-bed."
  fi
  return 0
}

# composer_advisory_block LOG -> 0 when a Composer log shows that a version was
# refused for its security advisories.
composer_advisory_block() {
  grep_q -E 'not loaded, because they are affected by security advisor' "${1:-/dev/null}"
}

# composer_allow_plugin ROOT PLUGIN -> let Composer run PLUGIN in ROOT's project
# (`ddev composer config allow-plugins.PLUGIN true`), unless the project already
# allows every plugin ("allow-plugins": true): adding one key there would turn
# that true into a list of one, and Composer would then refuse every other
# plugin, composer/installers included. Returns the config command's status.
composer_allow_plugin() {
  local root="${1:-}" plugin="${2:-}"
  [[ -n "$root" && -n "$plugin" ]] || return 1
  if [[ "$(jq -c '.config["allow-plugins"] // null' "$root/composer.json" 2> /dev/null || true)" == "true" ]]; then
    return 0
  fi
  ( cd "$root" && ddev composer config --no-plugins "allow-plugins.$plugin" true > /dev/null 2>&1 < /dev/null )
}
