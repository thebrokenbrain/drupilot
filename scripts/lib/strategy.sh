#!/usr/bin/env bash
# =============================================================================
# drupilot — scripts/lib/strategy.sh
# Core compatibility reasoning: requirement ranges, floors, core-matrix legs
# and recommend_core_target.
#
# Part of the shared library: scripts/lib/common.sh sources it with the other
# domain libs (never source it alone); see common.sh for the conventions.
# =============================================================================

# core_requirement_admits <constraint> <major> -> 0 when a Composer-style
# core_version_requirement admits some <major>.x release ('^10 || ^11' admits
# 11; '^8.8 || ^9 || ^10' does not; '>=10' does; '^10.3' does not). A
# heuristic over each `||` alternative's bounds (^, ~, >=, >, <, <=, =, X.*),
# enough to flag an obsolete requirement; an unreadable constraint returns 1.
core_requirement_admits() {
  printf '%s' "${1:-}" | tr -d "\"'" | tr '|' '\n' | AWKV_m="${2:-11}" awk '
    BEGIN { m = ENVIRON["AWKV_m"] + 0; ok = 0 }
    function maj(p,   v) { sub(/^(\^|~|>=|<=|>|<|==|=|v)+/, "", p); split(p, v, "."); return v[1] + 0 }
    {
      n = split($0, parts, /[[:space:],]+/); lo = -1; hi = 999; seen = 0
      for (i = 1; i <= n; i++) {
        p = parts[i]
        if (p == "" || p !~ /[0-9]/) continue
        seen = 1
        if (p ~ /^(\^|~)/) { x = maj(p); if (x > lo) lo = x; if (x < hi) hi = x }
        else if (p ~ /^>/) { x = maj(p); if (x > lo) lo = x }
        else if (p ~ /^<=/) { x = maj(p); if (x < hi) hi = x }
        else if (p ~ /^</) { x = maj(p); q = p; sub(/^</, "", q); if (q ~ /^[0-9]+(\.0)*$/) x = x - 1; if (x < hi) hi = x }
        else { x = maj(p); if (x > lo) lo = x; if (x < hi) hi = x }
      }
      if (seen && lo <= m && m <= hi) ok = 1
    }
    END { exit ok ? 0 : 1 }'
}

# release_covering RANGE MAXMAJOR PREVIEW -> whether a contrib release covers
# the declared core range RANGE (H8, ADR 0031), one JSON line {available,
# release, core_compatibility}, from release_history_rows lines on STDIN.
# A release counts when its status is published, it is not a -dev branch, it
# is stable (or any release with PREVIEW true: the target is a pre-release)
# and its core_compatibility admits every verified core minor of RANGE up to
# MAXMAJOR (core_range_minors); the first such row in feed order (the newest)
# is the release. available is true with one, false when the feed listed
# releases and none covers RANGE, "unknown" when it listed none or RANGE
# admits no verified minor.
release_covering() {
  local range="${1:-}" max="${2:-}" pv="${3:-false}" minors n v st cc
  minors="$(core_range_minors "$range" "$max")"
  n="$(printf '%s\n' "$minors" | grep -c . || true)"
  local seen=0
  while IFS="$(printf '\t')" read -r v st cc; do
    [[ -n "$v" ]] || continue
    seen=1
    [[ "$st" == "published" && -n "$cc" ]] || continue
    case "$v" in *-dev) continue;; esac
    if [[ "$pv" != "true" ]] && printf '%s' "$v" | grep_q -i -E -- '-(alpha|beta|rc)[0-9]*$'; then continue; fi
    [[ "$n" -gt 0 ]] || continue
    if [[ "$(printf '%s\n' "$minors" | core_requirement_minors "$cc" | grep -c . || true)" == "$n" ]]; then
      jq -n -c --arg v "$v" --arg c "$cc" '{available: true, release: $v, core_compatibility: $c}'
      return 0
    fi
  done
  if [[ "$seen" == "1" && "$n" -gt 0 ]]; then
    printf '{"available":false,"release":null,"core_compatibility":null}\n'
  else
    printf '{"available":"unknown","release":null,"core_compatibility":null}\n'
  fi
  return 0
}

# core_requirement_minors <constraint> -> the core minors (MAJOR.MINOR, one per
# line on STDIN) the Composer-style constraint admits some release of, in
# input order ('^10.3 || ^11' admits 10.3..10.x and 11.x; '~11.2.0' only 11.2;
# '>=10.2 <11.1.2' 10.2..11.1). Each `||` alternative is the AND of its
# bounds, as composer/semver reads them: ^X.Y and ~X.Y run to the next major,
# ~X.Y.Z to the next minor, X.Y.* / X.Y.Z / X.Y / X one minor (X.0 for a
# bare X), X.* the whole major, A - B up to B, >= / > from, < / <= up to; !=
# and <> exclude one release (no minor), a stability flag (@dev) or a
# pre-release suffix (-beta1, beta1) is dropped, and * or a lone @dev admits
# everything. An alternative with an unreadable token admits nothing.
core_requirement_minors() {
  AWKV_c="$(printf '%s' "${1:-}" | tr -d "\"'")" awk '
    function key(maj, mn) { return maj * 1000 + mn }
    # parse(t): VM, VN = major, minor; VG = 1 when a minor is given; VP = 2 /
    # 1 for a patch above / equal to 0, -1 for a wildcard patch; VW = 1 for a
    # wildcard minor (X.* / X.x); returns 0 when t is no version.
    function parse(t,   v, n) {
      # 11.x-dev names the development branch itself, which no release is.
      if (t ~ /[.]([xX]|[*])-[Dd][Ee][Vv]/) return 0
      sub(/^v/, "", t); sub(/@.*$/, "", t); sub(/-.*$/, "", t)
      sub(/[._]?([Aa][Ll][Pp][Hh][Aa]|[Bb][Ee][Tt][Aa]|[Rr][Cc]|[Pp][Aa][Tt][Cc][Hh]|[Pp][Ll]|[Dd][Ee][Vv]|[AaBbPp])[.0-9]*$/, "", t)
      if (t !~ /^[0-9]+(\.([0-9]+|\*|x|X))*$/) return 0
      n = split(t, v, ".")
      VM = v[1] + 0; VN = 0; VP = 0; VW = 0; VG = (n >= 2)
      if (n >= 2) { if (v[2] ~ /^[0-9]+$/) VN = v[2] + 0; else VW = 1 }
      if (n >= 3) { if (v[3] ~ /^[0-9]+$/) VP = (v[3] + 0 > 0) ? 2 : 1; else VP = -1 }
      return 1
    }
    function alt(a,   n, p, i, t, op, lo, hi, x) {
      gsub(/,/, " ", a)
      while (match(a, /(<>|>=|<=|!=|==|>|<|\^|~|=)[[:space:]]+/)) {
        op = substr(a, RSTART, RLENGTH); sub(/[[:space:]]+$/, "", op)
        a = substr(a, 1, RSTART - 1) op substr(a, RSTART + RLENGTH)
      }
      n = split(a, p, /[[:space:]]+/); lo = -1; hi = 1e9; x = 0
      for (i = 1; i <= n; i++) {
        t = p[i]
        sub(/@.*$/, "", t)
        if (t == "" && p[i] != "") { x = 1; continue }
        if (t == "") continue
        if (t == "*") { x = 1; continue }
        if (t == "-" && i < n && parse(p[i + 1])) {
          hi = (VG && !VW) ? key(VM, VN + 1) : key(VM + 1, 0); i++; continue
        }
        if (t ~ /^(!=|<>)/) { x = 1; continue }
        op = ""; if (match(t, /^(>=|<=|==|>|<|\^|~|=)/)) { op = substr(t, 1, RLENGTH); t = substr(t, RLENGTH + 1) }
        # "A - B": A is only the lower bound.
        if (op == "" && i < n && p[i + 1] == "-") op = ">="
        if (!parse(t)) return 0
        x = 1
        if (op == "^") { if (key(VM, VN) > lo) lo = key(VM, VN); if (key(VM + 1, 0) < hi) hi = key(VM + 1, 0) }
        else if (op == "~") {
          if (key(VM, VN) > lo) lo = key(VM, VN)
          t = (VP != 0) ? key(VM, VN + 1) : key(VM + 1, 0); if (t < hi) hi = t
        }
        else if (op == ">=" || op == ">") { if (key(VM, VN) > lo) lo = key(VM, VN) }
        else if (op == "<") { t = (VP == 2) ? key(VM, VN + 1) : key(VM, VN); if (t < hi) hi = t }
        else if (op == "<=") { if (key(VM, VN + 1) < hi) hi = key(VM, VN + 1) }
        else {
          if (key(VM, VN) > lo) lo = key(VM, VN)
          t = VW ? key(VM + 1, 0) : key(VM, VN + 1); if (t < hi) hi = t
        }
      }
      if (!x) return 0
      LO[NA] = lo; HI[NA] = hi; NA++
      return 1
    }
    BEGIN {
      NA = 0; c = ENVIRON["AWKV_c"]; gsub(/\|\|/, "|", c)
      na = split(c, alts, "|")
      for (j = 1; j <= na; j++) alt(alts[j])
    }
    /^[0-9]+\.[0-9]+$/ {
      split($0, m, "."); k = key(m[1] + 0, m[2] + 0)
      for (j = 0; j < NA; j++) if (LO[j] <= k && k < HI[j]) { print; next }
    }'
  return 0
}

# core_requirement_lowest <constraint> -> the lowest core version
# (MAJOR.MINOR.PATCH) the constraint admits ('^10.1.3 || ^11' -> 10.1.3,
# '>10.1.2' -> 10.1.3, '^10.3 || ^11' -> 10.3.0, '<11' -> 0.0.0), read like
# core_requirement_minors (an alternative with an unreadable token counts for
# nothing; pre-releases are ignored). Nothing when no alternative is readable.
core_requirement_lowest() {
  AWKV_c="$(printf '%s' "${1:-}" | tr -d "\"'")" awk '
    function k3(a, b, c) { return a * 1000000 + b * 1000 + c }
    BEGIN {
      c = ENVIRON["AWKV_c"]; gsub(/\|\|/, "|", c); na = split(c, alts, "|"); best = -1
      for (j = 1; j <= na; j++) {
        a = alts[j]; gsub(/,/, " ", a)
        while (match(a, /(<>|>=|<=|!=|==|>|<|\^|~|=)[[:space:]]+/)) {
          op = substr(a, RSTART, RLENGTH); sub(/[[:space:]]+$/, "", op)
          a = substr(a, 1, RSTART - 1) op substr(a, RSTART + RLENGTH)
        }
        n = split(a, p, /[[:space:]]+/); lo = 0; ok = 1; seen = 0
        for (i = 1; i <= n; i++) {
          t = p[i]; sub(/@.*$/, "", t)
          if (t == "") { if (p[i] != "") seen = 1; continue }
          if (t == "*") { seen = 1; continue }
          if (t == "-") { i++; continue }
          if (t ~ /^(<|!=|<>)/) { seen = 1; continue }
          op = ""; if (match(t, /^(>=|==|>|\^|~|=)/)) { op = substr(t, 1, RLENGTH); t = substr(t, RLENGTH + 1) }
          if (t ~ /[.]([xX]|[*])-[Dd][Ee][Vv]/) { ok = 0; break }
          sub(/^v/, "", t); sub(/-.*$/, "", t)
          sub(/[._]?([Aa][Ll][Pp][Hh][Aa]|[Bb][Ee][Tt][Aa]|[Rr][Cc]|[Pp][Aa][Tt][Cc][Hh]|[Pp][Ll]|[Dd][Ee][Vv]|[AaBbPp])[.0-9]*$/, "", t)
          if (t !~ /^[0-9]+(\.([0-9]+|\*|x|X))*$/) { ok = 0; break }
          m = split(t, v, ".")
          x1 = v[1] + 0; x2 = (m >= 2 && v[2] ~ /^[0-9]+$/) ? v[2] + 0 : 0; x3 = (m >= 3 && v[3] ~ /^[0-9]+$/) ? v[3] + 0 : 0
          if (op == ">") x3++
          seen = 1
          if (k3(x1, x2, x3) > lo) lo = k3(x1, x2, x3)
        }
        if (!ok || !seen) continue
        if (best < 0 || lo < best) best = lo
      }
      if (best >= 0) printf "%d.%d.%d", int(best / 1000000), int(best / 1000) % 1000, best % 1000
    }'
  return 0
}

# core_requirement_majors <constraint> -> the distinct majors the constraint's
# `||` alternatives start at, ascending, space-separated ('^10.3 || ^11 ||
# ^12' -> "10 11 12"; '>=10.2 <11.1.2' and '< 11.1.2 >= 10.2' -> "10"); an
# upper bound (<, <=) or an exclusion (!=, <>) starts nothing. Nothing when
# none can be read.
core_requirement_majors() {
  printf '%s' "${1:-}" | tr -d "\"'" | tr '|' '\n' | awk '
    {
      a = $0; gsub(/,/, " ", a)
      while (match(a, /(<>|>=|<=|!=|==|>|<|\^|~|=)[[:space:]]+/)) {
        op = substr(a, RSTART, RLENGTH); sub(/[[:space:]]+$/, "", op)
        a = substr(a, 1, RSTART - 1) op substr(a, RSTART + RLENGTH)
      }
      n = split(a, parts, /[[:space:]]+/)
      for (i = 1; i <= n; i++) {
        p = parts[i]
        if (p == "" || p ~ /^(<|!=)/) continue
        sub(/^(\^|~|>=|>|==|=|v)+/, "", p)
        if (p !~ /^[0-9]+/) continue
        split(p, v, "."); seen[v[1] + 0] = 1
        break
      }
    }
    END { out = ""; for (m = 0; m <= 999; m++) if (m in seen) out = out (out == "" ? "" : " ") m; printf "%s", out }'
  return 0
}

# core_floor_from_requirement <constraint> -> the lowest core MAJOR.MINOR the
# Composer-style constraint admits ('^10 || ^11' -> 10.0, '^10.3 || ^11' ->
# 10.3, '^9.2 || ^10' -> 9.2, '>=10.2' -> 10.2, '^11' -> 11.0). Upper bounds
# ('<', '<=', '!=') are ignored. Prints nothing (and returns 0) when no version
# can be read, so callers treat an unknown floor as "unknown", never guess.
core_floor_from_requirement() {
  printf '%s' "${1:-}" | tr -d "\"'" | tr '|' '\n' | awk '
    {
      n = split($0, parts, /[[:space:],]+/)
      for (i = 1; i <= n; i++) {
        p = parts[i]
        if (p == "" || p ~ /^(<|!=)/) continue
        sub(/^(\^|~|>=|>|==|=|v)+/, "", p)
        if (p !~ /^[0-9]+/) continue
        split(p, v, ".")
        maj = v[1] + 0; mn = (v[2] ~ /^[0-9]+$/) ? v[2] + 0 : 0
        if (!have || maj < bmaj || (maj == bmaj && mn < bmin)) { bmaj = maj; bmin = mn; have = 1 }
        break
      }
    }
    END { if (have) printf "%d.%d", bmaj, bmin }'
  return 0
}

# core_requirement_widen REQ MINOR -> REQ, widened to admit the core minor
# MINOR when it stops below it ('~11.4.0' on 11.5 -> '^11.4'; any other form
# gets an alternative, '>=11.2 <11.5' -> '>=11.2 <11.5 || ^11.5'). REQ as it
# is when it admits MINOR already, starts above it, or MINOR is no X.Y.
core_requirement_widen() {
  local req="${1:-}" minor="${2:-}" floor pin
  floor="$(core_floor_from_requirement "$req")"
  if [[ ! "$minor" =~ ^[0-9]+\.[0-9]+$ || -z "$floor" ]] || version_ge "$floor" "$minor" \
    || [[ -n "$(printf '%s\n' "$minor" | core_requirement_minors "$req")" ]]; then
    printf '%s' "$req"; return 0
  fi
  pin="$(printf '%s' "$req" | tr -d "\"' " | sed -n 's/^~\([0-9][0-9]*\.[0-9][0-9]*\(\.[0-9][0-9]*\)\{0,1\}\)$/\1/p')"
  if [[ -n "$pin" && "${pin%%.*}" == "${minor%%.*}" ]]; then printf '^%s' "${pin%.0}"
  else printf '%s || ^%s' "$req" "$minor"; fi
  return 0
}

# core_requirement_raise_floor <constraint> <MAJOR.MINOR> -> the constraint with
# its lowest admitted core raised to MAJOR.MINOR, keeping every higher major:
# ('^10 || ^11', 10.3) -> '^10.3 || ^11' · ('^10 || ^11', 11.1) -> '^11.1' ·
# ('^10.3 || ^11 || ^12', 10.2) -> unchanged · ('^11', 11.1) -> '^11.1' ·
# ('>=10.2', 10.3) -> '>=10.3' · ('', 10.3) -> '^10.3'. An alternative of a lower major is dropped; one of the
# same major whose minor is lower is replaced by ^MAJOR.MINOR. Used when a
# change needs a newer core than declared (e.g. plugin attributes whose
# annotation is removed: convert-attributes.sh). Pure: STDOUT only.
core_requirement_raise_floor() {
  local req="${1:-}" floor="${2:-}"
  [[ "$floor" =~ ^[0-9]+\.[0-9]+$ ]] || { printf '%s' "$req"; return 0; }
  printf '%s' "$req" | tr -d "\"'" | tr '|' '\n' | AWKV_f="$floor" awk '
    BEGIN { split(ENVIRON["AWKV_f"], f, "."); fmaj = f[1] + 0; fmin = f[2] + 0; out = ""; same = 0 }
    function add(s) { out = (out == "") ? s : out " || " s }
    {
      a = $0; sub(/^[ \t]+/, "", a); sub(/[ \t]+$/, "", a)
      if (a == "") next
      p = a; sub(/^(\^|~|>=|>|==|=|v)+/, "", p)
      if (p !~ /^[0-9]+/) { add(a); next }
      split(p, v, "."); maj = v[1] + 0; mn = (v[2] ~ /^[0-9]+$/) ? v[2] + 0 : 0
      if (maj < fmaj) next
      if (maj == fmaj) {
        same = 1
        if (mn < fmin) a = (a ~ /^>/) ? ">=" fmaj "." fmin : ((fmin > 0) ? "^" fmaj "." fmin : "^" fmaj)
      }
      add(a)
    }
    END {
      fl = (fmin > 0) ? "^" fmaj "." fmin : "^" fmaj
      if (!same) out = (out == "") ? fl : fl " || " out
      printf "%s", out
    }'
  return 0
}

# core_verify_legs <constraint> -> the core "legs" a Composer-style constraint
# asks to verify, one per line, lowest first: the lower bound of each declared
# major, as MAJOR.MINOR when an explicit minor above 0 is given, else MAJOR
# ('^10 || ^11' -> 10, 11 · '^10.3 || ^11' -> 10.3, 11 · '^11' -> 11 ·
# '>=10.2' -> 10.2). Majors below 10 are dropped (drupilot only verifies the
# Drupal 10 / 11 range phpstan-drupal 2.x supports). Upper bounds are ignored.
# Prints nothing when no version can be read. Pure: no I/O besides STDOUT.
core_verify_legs() {
  printf '%s' "${1:-}" | tr -d "\"'" | tr '|' '\n' | awk '
    {
      n = split($0, parts, /[[:space:],]+/)
      for (i = 1; i <= n; i++) {
        p = parts[i]
        if (p == "" || p ~ /^(<|!=)/) continue
        sub(/^(\^|~|>=|>|==|=|v)+/, "", p)
        if (p !~ /^[0-9]+/) continue
        split(p, v, ".")
        maj = v[1] + 0; mn = (v[2] ~ /^[0-9]+$/) ? v[2] + 0 : 0
        if (maj < 10) break
        if (!(maj in best) || mn < best[maj]) best[maj] = mn
        break
      }
    }
    END {
      for (m = 10; m <= 99; m++) {
        if (!(m in best)) continue
        if (best[m] > 0) printf "%d.%d\n", m, best[m]; else printf "%d\n", m
      }
    }'
  return 0
}

# core_matrix_legs <constraint> -> the legs verify-core-matrix.sh checks by
# default (--cores auto): core_verify_legs, plus the FLOOR minor of every
# major declared without a minor that is below the newest declared major or
# below Drupal 11, the test-bed's major ('^10 || ^11' -> 10.0, 10, 11; '^10' ->
# 10.0, 10; '^11' -> 11). A bare '^10' leg resolves to the newest
# 10.x, which cannot see an API added after 10.0 (e.g. the Block attribute,
# 10.2), so the floor is checked too; an explicit minor floor ('^10.3 || ^11'
# -> 10.3, 11) is already its own leg. Pure: STDOUT only.
core_matrix_legs() {
  local legs top
  legs="$(core_verify_legs "${1:-}")"
  [[ -n "$legs" ]] || return 0
  top="$(printf '%s\n' "$legs" | tail -n 1 | cut -d. -f1)"
  printf '%s\n' "$legs" | awk -v top="$top" '
    { split($0, v, "."); if ($0 !~ /\./ && (v[1] + 0 < top + 0 || v[1] + 0 < 11)) print v[1] ".0"; print }'
  return 0
}

# ---------------------------------------------------------------------------
# Core compatibility target (info.yml core_version_requirement) reasoning
# ---------------------------------------------------------------------------
# drupilot policy: a port to Drupal 11 has a PHP floor equal to the resolved
# DRUPILOT_PHP_TARGET (>= 8.3). Drupal 10 itself allows PHP 8.1, so KEEPING D10
# (`^10 || ^11`) must ALSO declare composer `require.php: ">=<target>"` —
# otherwise a D10 + PHP<target site installs the module and then fatals at
# runtime. `^11` alone needs no require.php (core enforces its own minimum).
#
# strategy_decide <subject> [target_major] [phase] [bc_override] -> the core
# target DECISION for a port to Drupal T (default 11), as one JSON record:
#   {target, php_target, current, floor_strategy, detected_floor,
#    has_composer, strategy_input, legacy_note, had_prev, current_has_target,
#    bc_break, branch (keep-current|keep-d10|d11-only, the 0.9 names),
#    resolved (the 0.9 name), resolved_v1 (keep-current|keep-previous|
#    target-only), prev_decl_floor, api_floor, api_attr, repl_floor,
#    repl_why, code_floor (the higher of api_floor and repl_floor), core_floor,
#    d10_dropped, target_compatible (true|false|null), req, composer,
#    require_php, effective_floor, d10_support, kc_raised, kc_widened (the core minor a
#    pinned range was widened to admit, else ""), kc_decl_floor,
#    req_prev, kc_dropped, current_has_eol, default_floor and keep_range (the
#    target's default keep-previous range and its floor), prev_php_min and
#    own_php_min (the PHP minimum of the kept previous-major minor and of T.0)}
# recommend_core_target renders core-strategy.sh's 0.9 JSON from it (for
# T = 11 byte for byte), and scripts/analysis/upgrade-path.sh builds the plan's range
# from it (any T). For T the ranges come from config/targets/<T>.json
# .default_ranges (keep-previous / target-only: '^10 || ^11' / '^11' for 11),
# the "older major" signals are the majors 8..T-1, P is resolve_php_target_for
# T (8.3 for 11, 8.5 for 12 unless one is set), the PHP floor never goes below
# the php_min of the kept previous-major minor (8.1 for every 10.x), and auto
# keeps the previous major only while targets/<T-1>.json's status is not eol
# (X15: a data commit flips it). T must be a major (else {} and return 1). It
# never asserts anything: upgrade-path.sh checks the plan.
strategy_decide() {
  local subject="${1:-$PWD}" t="${2:-11}" phase="${3:-port}" bc_override="${4:-auto}"
  have_cmd jq && [[ "$t" =~ ^[0-9]+$ ]] || { printf '{}\n'; return 1; }
  local prev=$((t - 1)) pre_re kp_range to_range default_floor prev_php_min
  pre_re="$(seq 8 "$prev" | tr '\n' '|' | sed 's/|$//')"
  kp_range="$(target_get "$t" '.default_ranges["keep-previous"]')"
  to_range="$(target_get "$t" '.default_ranges["target-only"]')"
  [[ -n "$kp_range" ]] || kp_range="^$prev || ^$t"
  [[ -n "$to_range" ]] || to_range="^$t"
  default_floor="$(core_floor_from_requirement "$kp_range")"
  [[ -n "$default_floor" ]] || default_floor="$prev.0"

  local php_target current_req
  php_target="$(resolve_php_target_for "$t")"
  current_req="$(subject_core_requirement "$subject" 2>/dev/null || true)"
  current_req="$(trim "$current_req")"

  local floor_strategy detected_floor has_composer="false"
  floor_strategy="$(config_get DRUPILOT_REQUIRE_PHP_FLOOR detect)"; floor_strategy="$(lc "$floor_strategy")"
  case "$floor_strategy" in target|detect) : ;; *) floor_strategy="detect";; esac
  detected_floor="$(trim "${DRUPILOT_DETECTED_PHP_FLOOR:-}")"
  [[ -f "$subject/composer.json" ]] && has_composer="true"
  # A theme of templates, CSS and JavaScript alone: no PHP floor to scan or
  # confirm, and no Rector replacement to verify (the 1.3 site test, acme_front).
  local has_php="true"
  [[ -d "$subject" ]] && ! subject_has_php "$subject" && has_php="false"

  # --- strategy resolution (auto default; KEEP_D10 legacy override) --------
  local strat keep_override legacy_note=""
  # The 0.9 names stay the vocabulary here, as emitted and persisted for T=11
  # (CC-07): the 1.0 names are read as them (target-only = d11-only,
  # keep-previous = keep-d10; widest = keep-d10 while the two ranges are the
  # same, as for T=11), any other value is auto, as in 0.9. Read without the
  # alias layer, so the KEEP_D10 boolean takes its own 0.9 path below (its
  # migrations.json rows give every other reader the same answer).
  strat="$(config_get_noalias DRUPILOT_CORE_TARGET_STRATEGY auto)"; strat="$(lc "$strat")"
  case "$strat" in
    target-only) strat="d11-only";;
    keep-previous) strat="keep-d10";;
    widest) if [[ "$(target_get "$t" '.default_ranges.widest')" == "$kp_range" ]]; then strat="keep-d10"; fi;;
  esac
  case "$strat" in d11-only|keep-d10|auto) : ;; *) strat="auto";; esac
  keep_override="$(config_get DRUPILOT_KEEP_D10 "")"
  if [[ "$strat" == "auto" && -n "$keep_override" ]]; then
    case "$(lc "$keep_override")" in
      1|true|yes|on)  strat="keep-d10"; legacy_note="DRUPILOT_KEEP_D10 legacy override";;
      0|false|no|off) strat="d11-only"; legacy_note="DRUPILOT_KEEP_D10 legacy override";;
    esac
  fi

  # --- current support signals --------------------------------------------
  local had_pre11=0 current_has_11=0
  if [[ -n "$current_req" ]] && printf '%s' "$current_req" | grep_q -E "(^|[^0-9])($pre_re)([^0-9]|\$)"; then had_pre11=1; fi
  # Admits T, not merely names it: '>=8.9 < 11.0.0-stable' names 11 as the
  # bound that excludes it (training run 03, like_dislike), '>=10' admits it.
  if [[ -n "$current_req" ]] && constraint_admits_major "$current_req" "$t"; then current_has_11=1; fi

  # --- BC-break detection (drives the SemVer major bump) ------------------
  local bc_break=0
  [[ "$phase" == "refactor" ]] && bc_break=1
  case "$(lc "$bc_override")" in
    yes|true|1) bc_break=1;;
    no|false|0) bc_break=0;;
  esac

  # --- resolve `auto` into a concrete strategy ----------------------------
  local resolved prev_eol=0
  # A major below the oldest one the data holds (Drupal 9) is end-of-life too.
  if [[ "$(target_get "$prev" '.status')" == "eol" || ! -r "$(version_data_dir)/targets/$prev.json" ]]; then prev_eol=1; fi
  if [[ "$strat" == "auto" ]]; then
    if [[ "$bc_break" == "1" ]]; then
      resolved="d11-only"
    elif [[ "$prev_eol" == "1" ]]; then
      resolved="d11-only"           # the previous major is end-of-life (X15)
    elif [[ "$had_pre11" == "1" || -z "$current_req" ]]; then
      resolved="keep-d10"           # widest BC-preserving set
    else
      resolved="d11-only"           # already T-only; nothing older to keep
    fi
  else
    resolved="$strat"
  fi
  # Already T-compatible with no BC break, and the strategy left on 'auto':
  # keep the existing declaration verbatim (keep-current, CC-36).
  local keep_current=0
  if [[ "$strat" == "auto" && "$current_has_11" == "1" && "$bc_break" == "0" && -n "$current_req" ]]; then
    keep_current=1; resolved="keep-current"
  fi

  # --- core minor floor ----------------------------------------------------
  # Never lower a declared previous-major minor floor ('^10.3' stays
  # '^10.3 || ^11'), never below the target's default keep-previous floor,
  # never below the minor shipping a plugin attribute class the code uses, and
  # never below the minor shipping the replacement of an API the code still
  # needs (subject_replacement_floor: format_size() -> ByteSizeMarkup, 10.2).
  local d10_decl_floor="" api_floor="" api_attr="" core_floor="$default_floor" _af d10_dropped=0
  local repl_floor="" repl_why="" _rf _df code_floor=""
  d10_decl_floor="$(core_verify_legs "$current_req" | awk -F. -v p="$prev" '!d && $1 == p { print ($2 == "" ? p ".0" : $0); d = 1 }')"
  if [[ -n "$d10_decl_floor" ]] && version_ge "$d10_decl_floor" "$default_floor"; then core_floor="$d10_decl_floor"; fi
  _af="$(subject_attribute_floor "$subject")"
  if [[ -n "$_af" ]]; then
    api_floor="${_af%%$'\t'*}"; api_attr="${_af#*$'\t'}"
    version_ge "$core_floor" "$api_floor" || core_floor="$api_floor"
  fi
  _rf="$(subject_replacement_floor "$subject" "$t")"
  if [[ -n "$_rf" ]]; then
    repl_floor="${_rf%%$'\t'*}"; repl_why="${_rf#*$'\t'}"
    version_ge "$core_floor" "$repl_floor" || core_floor="$repl_floor"
  fi
  # A dependency of the same root that starts higher (another custom module,
  # a custom base theme): the subject cannot install below it either.
  _df="$(subject_dependency_floor "$subject" "$prev")"
  if [[ -n "$_df" ]] && ! version_ge "$core_floor" "${_df%%$'\t'*}"; then
    core_floor="${_df%%$'\t'*}"; repl_floor="$core_floor"; repl_why="${_df#*$'\t'}"
  fi
  # The floor of the code itself: the higher of the two.
  code_floor="$api_floor"
  if [[ -n "$repl_floor" ]] && { [[ -z "$code_floor" ]] || ! version_ge "$code_floor" "$repl_floor"; }; then code_floor="$repl_floor"; fi
  if [[ "$keep_current" == "0" && "$resolved" == "keep-d10" && "${core_floor%%.*}" -ge "$t" ]]; then
    resolved="d11-only"
    if [[ -n "$api_floor" && "$code_floor" == "$api_floor" ]]; then
      legacy_note="the code uses $api_attr, which exists only from core $api_floor"
    else
      legacy_note="$repl_why"
    fi
    d10_dropped=1
  fi
  # The previous major's own PHP minimum (8.1 for every Drupal 10 minor).
  prev_php_min="$(target_get "$prev" ".minors[\"${core_floor}\"].php_min")"
  [[ -n "$prev_php_min" ]] || prev_php_min="$(target_get "$prev" ".minors[\"$prev.0\"].php_min")"
  [[ -n "$prev_php_min" ]] || prev_php_min="8.1"
  # The target's own: what its core enforces by itself.
  local own_php_min
  own_php_min="$(target_get "$t" ".minors[\"$t.0\"].php_min")"

  # --- target compatibility of the detected floor -------------------------
  local target_compat="null"
  if [[ -n "$detected_floor" ]]; then
    if version_ge "$php_target" "$detected_floor"; then target_compat="true"; else target_compat="false"; fi
  fi

  # --- requirement + composer constraint + require.php ----------------------
  local branch req composer require_php="" effective_floor="" d10_support="n/a"
  local kc_raised=0 kc_widened="" kc_bed="" kc_decl_floor="" req_pre11=0 kc_dropped=0 current_has_eol=0 f
  if [[ "$keep_current" == "1" ]]; then
    branch="keep-current"
    req="$current_req"; composer="$current_req"
    kc_decl_floor="$(core_floor_from_requirement "$current_req")"
    if [[ -n "$code_floor" && -n "$kc_decl_floor" ]] && ! version_ge "$kc_decl_floor" "$code_floor"; then
      req="$(core_requirement_raise_floor "$current_req" "$code_floor")"; composer="$req"; kc_raised=1
    fi
    # A range pinned below the core it has to run on ('~11.4.0', 11.5): the
    # module could not be installed there. That core is the one its Drupal
    # root runs when it is a T core, else T's newest released minor (the one
    # a test-bed gets).
    kc_bed="$(drupal_run_root "$subject" 2> /dev/null || true)"
    [[ -z "$kc_bed" ]] || kc_bed="$(drupal_core_version "$kc_bed" | sed -n 's/^\([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p')"
    [[ "${kc_bed%%.*}" == "$t" ]] || kc_bed="$(target_released_minor "$t")"
    f="$(core_requirement_widen "$req" "$kc_bed")"
    if [[ "$f" != "$req" ]]; then req="$f"; composer="$req"; kc_widened="$kc_bed"; fi
    if printf '%s' "$req" | grep_q -E "(^|[^0-9])($pre_re)([^0-9]|\$)"; then req_pre11=1; fi
    if [[ "$had_pre11" == "1" && "$req_pre11" == "0" ]]; then resolved="d11-only"; kc_dropped=1; fi
    if [[ "$req_pre11" == "1" ]]; then
      require_php=">=$php_target"
      if [[ "$floor_strategy" == "detect" && -n "$detected_floor" ]]; then
        f="$detected_floor"
        version_ge "$f" "$prev_php_min" || f="$prev_php_min"
        version_ge "$php_target" "$f" || f="$php_target"
        effective_floor="$f"; require_php=">=$f"
      fi
      d10_support="declared-not-verified"
    fi
    if printf '%s' "$current_req" | grep_q -E '(^|[^0-9])(8|9)([^0-9]|$)'; then current_has_eol=1; fi
  elif [[ "$resolved" == "keep-d10" ]]; then
    branch="keep-d10"
    req="$kp_range"
    [[ "$core_floor" != "$default_floor" ]] && req="^$core_floor || ^$t"
    composer="$req"
    require_php=">=$php_target"
    if [[ "$floor_strategy" == "detect" && -n "$detected_floor" ]]; then
      f="$detected_floor"
      version_ge "$f" "$prev_php_min" || f="$prev_php_min"
      version_ge "$php_target" "$f" || f="$php_target"
      effective_floor="$f"
      require_php=">=$f"
    fi
    d10_support="declared-not-verified"
  else
    branch="d11-only"
    req="$to_range"
    if [[ "${core_floor%%.*}" == "$t" && "$core_floor" != "$t.0" ]]; then req="^$core_floor"; fi
    composer="$req"
    # A target whose core runs below the PHP the code needs (Drupal 10 from
    # 8.1, code with PHP 8.2 constructs) declares it, as a kept range does.
    if [[ -n "$detected_floor" && -n "$own_php_min" && "$target_compat" == "true" ]] && ! version_ge "$own_php_min" "$detected_floor"; then
      effective_floor="$detected_floor"; require_php=">=$detected_floor"
    fi
  fi

  local v1
  case "$resolved" in keep-current) v1="keep-current";; keep-d10) v1="keep-previous";; *) v1="target-only";; esac
  jq -n -c \
    --argjson t "$t" --arg php_target "$php_target" --arg current "$current_req" \
    --arg floor_strategy "$floor_strategy" --arg detected_floor "$detected_floor" \
    --argjson has_composer "$has_composer" --argjson has_php "$has_php" --arg strat "$strat" --arg legacy_note "$legacy_note" \
    --argjson had_prev "$had_pre11" --argjson has_t "$current_has_11" --argjson bc_break "$bc_break" \
    --arg branch "$branch" --arg resolved "$resolved" --arg v1 "$v1" \
    --arg prev_decl_floor "$d10_decl_floor" --arg api_floor "$api_floor" --arg api_attr "$api_attr" \
    --arg repl_floor "$repl_floor" --arg repl_why "$repl_why" --arg code_floor "$code_floor" \
    --arg core_floor "$core_floor" --argjson d10_dropped "$d10_dropped" \
    --argjson target_compat "$target_compat" --arg req "$req" --arg composer "$composer" \
    --arg require_php "$require_php" --arg effective_floor "$effective_floor" --arg d10_support "$d10_support" \
    --argjson kc_raised "$kc_raised" --arg kc_widened "$kc_widened" --arg kc_decl_floor "$kc_decl_floor" --argjson req_prev "$req_pre11" \
    --argjson kc_dropped "$kc_dropped" --argjson eol "$current_has_eol" \
    --arg default_floor "$default_floor" --arg kp_range "$kp_range" --arg prev_php_min "$prev_php_min" --arg own_php_min "$own_php_min" \
    '{target: $t, php_target: $php_target, current: $current, floor_strategy: $floor_strategy,
      detected_floor: $detected_floor, has_composer: $has_composer, has_php: $has_php, strategy_input: $strat,
      legacy_note: $legacy_note, had_prev: ($had_prev == 1), current_has_target: ($has_t == 1),
      bc_break: ($bc_break == 1), branch: $branch, resolved: $resolved, resolved_v1: $v1,
      prev_decl_floor: $prev_decl_floor, api_floor: $api_floor, api_attr: $api_attr,
      repl_floor: $repl_floor, repl_why: $repl_why, code_floor: $code_floor,
      core_floor: $core_floor, d10_dropped: ($d10_dropped == 1), target_compatible: $target_compat,
      req: $req, composer: $composer, require_php: $require_php, effective_floor: $effective_floor,
      d10_support: $d10_support, kc_raised: ($kc_raised == 1), kc_widened: $kc_widened, kc_decl_floor: $kc_decl_floor,
      req_prev: ($req_prev == 1), kc_dropped: ($kc_dropped == 1), current_has_eol: ($eol == 1),
      default_floor: $default_floor, keep_range: $kp_range, prev_php_min: $prev_php_min, own_php_min: $own_php_min}'
}

# strategy_persist_name VALUE [T] -> the name to write for a configured
# strategy (CC-07): for T=11 (default: resolve_target_major) the 0.9 name of
# a renamed value (keep-previous -> keep-d10, target-only -> d11-only,
# config/migrations.json value_aliases); for another T the new name
# (keep-d10 -> keep-previous). auto and widest are written as they are.
strategy_persist_name() {
  local v="${1:-}" t="${2:-}"
  [[ -n "$t" ]] || t="$(resolve_target_major)"
  if [[ "$t" == "11" ]]; then value_alias_legacy DRUPILOT_CORE_TARGET_STRATEGY "$v"
  else value_alias_new DRUPILOT_CORE_TARGET_STRATEGY "$v"; fi
  return 0
}

# core_requirement_drops_major CURRENT FINAL -> 0 when FINAL no longer
# admits a core major CURRENT named ('^8 || ^9' -> '^10 || ^11' drops 8 and
# 9), 1 otherwise (and for an empty CURRENT). The majors are the leading
# numbers of the version tokens, as recommend_core_target has always read
# them.
core_requirement_drops_major() {
  local cur="${1:-}" fin="${2:-}" m fin_majors
  [[ -n "$cur" ]] || return 1
  fin_majors="$(printf '%s' "$fin" | grep -oE '[0-9]+(\.[0-9]+)*' | sed -E 's/\..*//' | sort -u)"
  for m in $(printf '%s' "$cur" | grep -oE '[0-9]+(\.[0-9]+)*' | sed -E 's/\..*//' | sort -u); do
    printf '%s\n' "$fin_majors" | grep_q -x "$m" || return 0
  done
  return 1
}

# core_version_bump CURRENT FINAL [BC] [T] -> major | minor | patch: the
# SemVer bump of a contrib release whose core_version_requirement goes from
# CURRENT (empty: none was declared) to FINAL. MAJOR when FINAL drops a core
# major CURRENT supported (core_requirement_drops_major) or BC is true (a
# refactor, an asserted API break); MINOR when CURRENT did not admit T
# (default resolve_target_major); PATCH otherwise. Nothing for an empty
# FINAL.
core_version_bump() {
  local cur="${1:-}" fin="${2:-}" bc="${3:-false}" t="${4:-}"
  [[ -n "$fin" ]] || return 0
  [[ -n "$t" ]] || t="$(resolve_target_major)"
  if [[ "$bc" == "true" ]] || core_requirement_drops_major "$cur" "$fin"; then printf 'major'
  elif [[ -z "$cur" ]] || ! printf '%s' "$cur" | grep_q -E "(^|[^0-9])$t([^0-9]|\$)"; then printf 'minor'
  else printf 'patch'; fi
  return 0
}

# recommend_core_target <subject> [phase] [bc_override] [T] -> recommendation JSON
# for a port to the major T (default subject_target_major). strategy carries the
# 0.9 names for T = 11 and the 1.0 ones for another T (CC-07); d10_support is
# the previous major's (T - 1):
#   { strategy, phase, current_core_version_requirement,
#     recommended_core_version_requirement, composer_core_constraint,
#     require_php (string|null), version_bump (major|minor|patch),
#     bc_break (bool), php_target, d10_support, verify_cores:[...],
#     rationale:[...], warnings:[...] }
#   verify_cores: the core legs scripts/analysis/verify-core-matrix.sh checks for
#   the recommended requirement (core_matrix_legs), e.g. ["10.0","10","11"].
#   The recommended requirement never lowers a declared previous-major floor
#   ('^10.3' -> '^10.3 || ^11') and never goes below the floor of a plugin
#   attribute class the code uses (subject_attribute_floor; one that exists only
#   in Drupal 11 turns keep-d10 into d11-only, e.g. '^11.1'), nor below the
#   minor shipping the replacement of an API the code still needs
#   (subject_replacement_floor: format_size() -> '^10.2 || ^11').
#   phase: port | refactor (default port). bc_override: auto | yes | no.
recommend_core_target() {
  local subject="${1:-$PWD}" phase="${2:-port}" bc_override="${3:-auto}"
  have_cmd jq || { printf '{}\n'; return 1; }
  local rec t="${4:-}" pv kp pphp ophp dfloor label
  [[ "$t" =~ ^[0-9]+$ ]] || t="$(subject_target_major "$subject")"
  pv=$((t - 1))
  rec="$(strategy_decide "$subject" "$t" "$phase" "$bc_override")" || { printf '{}\n'; return 1; }
  # The decision, field by field (one jq call; @sh keeps every value literal).
  local php_target current_req floor_strategy detected_floor has_composer has_php legacy_note
  local branch resolved d10_decl_floor api_floor api_attr repl_floor repl_why code_floor dec_t core_floor d10_dropped target_compat
  local req composer require_php effective_floor d10_support kc_raised kc_widened kc_decl_floor
  local req_pre11 kc_dropped current_has_eol current_has_11 bc_break
  eval "$(printf '%s' "$rec" | jq -r '@sh "php_target=\(.php_target) current_req=\(.current)
    floor_strategy=\(.floor_strategy) detected_floor=\(.detected_floor) has_composer=\(.has_composer) has_php=\(if .has_php == false then "false" else "true" end)
    legacy_note=\(.legacy_note) branch=\(.branch) resolved=\(.resolved)
    d10_decl_floor=\(.prev_decl_floor) api_floor=\(.api_floor) api_attr=\(.api_attr)
    repl_floor=\(.repl_floor) repl_why=\(.repl_why) code_floor=\(.code_floor) dec_t=\(.target)
    core_floor=\(.core_floor) d10_dropped=\(.d10_dropped) target_compat=\(.target_compatible)
    req=\(.req) composer=\(.composer) require_php=\(.require_php)
    effective_floor=\(.effective_floor) d10_support=\(.d10_support) kc_raised=\(.kc_raised) kc_widened=\(.kc_widened)
    kc_decl_floor=\(.kc_decl_floor) req_pre11=\(.req_prev) kc_dropped=\(.kc_dropped)
    current_has_eol=\(.current_has_eol) current_has_11=\(.current_has_target) bc_break=\(.bc_break)
    kp=\(.keep_range) pphp=\(.prev_php_min) ophp=\(.own_php_min) dfloor=\(.default_floor)"')"
  # A minor floor to show as an example, above the floor this range keeps
  # (the default one, or the declared/API floor when it is higher).
  local exf="$dfloor"
  if [[ -n "$core_floor" ]] && version_ge "$core_floor" "$dfloor"; then exf="$core_floor"; fi
  local ex="$pv.3"
  if version_ge "$exf" "$ex"; then ex="$pv.$((${exf#*.} + 1))"; fi
  # The names this target's outputs carry (CC-07).
  label="$(strategy_persist_name "$resolved" "$t")"
  local -a rationale=() warnings=() suggested=()

  if [[ "$target_compat" == "false" ]]; then
    warnings+=("The code uses PHP $detected_floor-only constructs but DRUPILOT_PHP_TARGET is $php_target — it will fatal on a Drupal $t site running PHP $php_target. Raise DRUPILOT_PHP_TARGET to $detected_floor (confirm it is supported on the target Drupal $t branch) or remove the construct.")
  fi

  if [[ "$branch" == "keep-current" ]]; then
    if [[ -n "$kc_widened" ]]; then
      rationale+=("The module declares Drupal $t support, but '$current_req' stops below Drupal $kc_widened, where it could not be installed: widened to '$req' (minimal change).")
    else
      rationale+=("The module already declares a Drupal $t-compatible requirement ('$current_req'); keeping it unchanged (minimal change). Use the core-target choice to narrow it if you want.")
    fi
    if [[ "$kc_raised" == "true" ]]; then
      if [[ -n "$api_floor" && "$code_floor" == "$api_floor" ]]; then
        rationale+=("The code uses $api_attr, which exists only from core $api_floor: the declared floor $kc_decl_floor is raised ('$current_req' -> '$req').")
      else
        rationale+=("The declared floor $kc_decl_floor is raised ('$current_req' -> '$req'): $repl_why.")
      fi
    fi
    if [[ "$kc_dropped" == "true" ]]; then
      if [[ -n "$api_floor" && "$code_floor" == "$api_floor" ]]; then
        warnings+=("Drupal $pv cannot be kept: the code uses $api_attr, which exists only from core $api_floor (PHPStan reports the unknown class on Drupal $pv). Keep the annotation instead of the attribute to stay on '$current_req'.")
      else
        warnings+=("Drupal $((dec_t - 1)) cannot be kept: $repl_why.")
      fi
    fi
    if [[ "$req_pre11" == "true" ]]; then
      warnings+=("The kept requirement still allows Drupal $pv ('$req'); its Drupal $pv compatibility is DECLARED, not verified — run verify-core-matrix.sh (static check on a Drupal $pv core) and install/test on Drupal $pv before relying on it.")
    fi
    if [[ "$current_has_eol" == "true" ]]; then
      suggested+=("The requirement still lists EOL Drupal 8/9 ('$current_req'); narrow it (e.g. to '$kp' or '^$t') via the core-target choice if you no longer support them.")
    fi
  elif [[ "$branch" == "keep-d10" ]]; then
    rationale+=("Strategy: $label ('$req')${legacy_note:+ ($legacy_note)}.")
    if [[ "$core_floor" != "$dfloor" ]]; then
      if [[ -n "$api_floor" && "$core_floor" == "$api_floor" && "$api_floor" != "$d10_decl_floor" ]]; then
        rationale+=("Drupal $pv floor $core_floor: the code uses $api_attr, which exists only from core $api_floor.")
      elif [[ -n "$repl_floor" && "$core_floor" == "$repl_floor" && "$repl_floor" != "$d10_decl_floor" ]]; then
        rationale+=("Drupal ${core_floor%%.*} floor $core_floor: $repl_why.")
      else
        rationale+=("Drupal $pv floor $core_floor: the declared minor floor ('$current_req') is kept, never lowered.")
      fi
    fi
    if [[ "$floor_strategy" == "detect" && -n "$detected_floor" ]]; then
      if [[ "$has_php" != "true" ]]; then
        rationale+=("PHP floor: the subject has no PHP of its own, so only core's own minimum applies (require.php \">=$effective_floor\").")
      elif [[ "$effective_floor" != "$php_target" ]]; then
        if [[ "$effective_floor" != "$detected_floor" ]]; then
          rationale+=("The code's detected PHP floor is $detected_floor (heuristic scan); Drupal $pv itself needs PHP $effective_floor, so the floor is $effective_floor, below the target $php_target — require.php is widened to \">=$effective_floor\" for genuine Drupal $pv (PHP $effective_floor) support.")
        else
          rationale+=("Detected PHP floor is $effective_floor (heuristic scan), below the target $php_target — require.php is widened to \">=$effective_floor\" for genuine Drupal $pv (PHP $effective_floor) support.")
        fi
        warnings+=("require.php was lowered to \">=$effective_floor\" from a best-effort syntactic scan. CONFIRM with PHPCompatibility (testVersion $effective_floor-) before release: a missed newer construct would let a Drupal $pv + PHP<$php_target site install and then fatal at runtime. Set DRUPILOT_REQUIRE_PHP_FLOOR=target to keep the conservative \">=$php_target\".")
      else
        rationale+=("PHP floor is the target ($php_target): the scan found PHP 8.2/8.3-only constructs (or the detected floor equals the target).")
      fi
    else
      rationale+=("PHP floor is the target ($php_target); keeping Drupal $pv declares composer require.php \">=$php_target\". (Set DRUPILOT_REQUIRE_PHP_FLOOR=detect to derive a narrower, code-based floor.)")
    fi
    # A floor Drupal $pv itself requires needs no require.php to be enforced.
    local floor_by_core=false
    version_ge "$pphp" "${effective_floor:-$php_target}" && floor_by_core=true
    [[ "$floor_by_core" == "true" ]] \
      || warnings+=("Drupal $pv's own minimum is PHP $pphp, but this port's floor is ${effective_floor:-$php_target}. require.php \"$require_php\" blocks D$pv sites below that floor at install time (composer) rather than fataling at runtime. If you do not need the D$pv transition window, drop to '^$t'.")
    if [[ "$has_composer" != "true" && "$floor_by_core" != "true" ]]; then
      warnings+=("This module has no composer.json, so require.php cannot be declared anywhere — an info.yml-only '$req' module has NO way to enforce the PHP floor, and a D$pv + low-PHP site would install and fatal. Either add a composer.json with \"require\": { \"php\": \"$require_php\" }, or declare '^$t' only.")
      suggested+=("Add a composer.json declaring \"require\": { \"php\": \"$require_php\" } (or drop to '^$t'), so the PHP floor of the '$req' declaration is actually enforced.")
    fi
    local digests_note=""
    if config_bool DRUPILOT_USE_DIGESTS_RULES 1; then
      digests_note=" The AI digests / ad-hoc Rector layer may introduce replacements newer than Drupal $exf, so a raised minor (e.g. '^$ex || ^$t') is more likely — check it."
    fi
    if [[ "$has_php" != "true" ]]; then
      warnings+=("Drupal $pv compatibility is DECLARED, not verified: the subject has no PHP, so its templates, libraries and base theme decide it. Install it on a Drupal $pv site to check.")
    else
    warnings+=("Drupal $pv compatibility is DECLARED, not verified. drupal-rector's standard replacements are usually available across all of Drupal $pv (deprecation contract), but this was not checked here. If the port uses an API added in a later $pv.x minor, set core_version_requirement to e.g. '^$ex || ^$t'; if it uses an API absent from Drupal $pv, drop to '^$t'.$digests_note")
    fi
    suggested+=("Verify Drupal $pv compatibility before relying on the '$req' declaration: verify-core-matrix.sh runs PHPStan + php -l against a Drupal $pv core (static); install on a Drupal $pv site or run the test suite against Drupal $pv for runtime proof.")
  else
    rationale+=("Strategy: $label ('$req')${legacy_note:+ ($legacy_note)}.")
    if [[ "$d10_dropped" == "true" ]]; then
      if [[ -n "$api_floor" && "$code_floor" == "$api_floor" ]]; then
        warnings+=("Drupal $pv cannot be kept: the code uses $api_attr, which exists only from core $api_floor (PHPStan reports the unknown class on Drupal $pv). Keep the annotation instead of the attribute to stay on '$kp'.")
      else
        warnings+=("Drupal $((dec_t - 1)) cannot be kept: $repl_why.")
      fi
    fi
    [[ -n "$ophp" ]] || ophp="$php_target"
    if [[ -n "$require_php" ]]; then
      rationale+=("The code needs PHP $effective_floor and Drupal $t runs from PHP $ophp: composer require.php \"$require_php\" keeps it off the older ones.")
    else
      rationale+=("Drupal $t enforces PHP $ophp itself, so no composer require.php is needed.")
    fi
  fi

  # --- version bump (SemVer for Drupal contrib) ---------------------------
  # drops_major: the recommended requirement no longer supports a core major the
  # current one did (e.g. '^8 || ^9' -> '$kp' drops 8 AND 9). Dropping a
  # previously-supported core major is backwards-incompatible -> MAJOR,
  # regardless of the strategy.
  local drops_major=0 version_bump
  core_requirement_drops_major "$current_req" "$req" && drops_major=1
  version_bump="$(core_version_bump "$current_req" "$req" "$bc_break" "$dec_t")"
  if [[ "$version_bump" == "major" ]]; then
    [[ "$drops_major" == "1" ]] && rationale+=("Dropping a previously-supported Drupal core major (current '${current_req:-none}' -> '$req') is backwards-incompatible -> MAJOR (cut a new N+1.0.x branch).")
    [[ "$bc_break" == "true" ]] && rationale+=("Phase 2 refactor / asserted public-API BC break -> MAJOR.")
  elif [[ "$version_bump" == "minor" ]]; then
    rationale+=("Adding Drupal $t support without dropping a supported core major -> MINOR.")
  else
    rationale+=("No core-major change and no API break -> PATCH.")
  fi

  # --- core legs to verify (verify-core-matrix.sh --cores auto) -------------
  local verify_cores_json
  verify_cores_json="$(core_matrix_legs "$req" | jq -R . | jq -sc 'map(select(length > 0))' 2>/dev/null || printf '[]')"
  [[ -n "$verify_cores_json" ]] || verify_cores_json='[]'

  # --- emit JSON ----------------------------------------------------------
  jq -n \
    --arg strategy "$label" \
    --arg phase "$phase" \
    --arg current "$current_req" \
    --arg req "$req" \
    --arg composer "$composer" \
    --arg require_php "$require_php" \
    --arg version_bump "$version_bump" \
    --arg php_target "$php_target" \
    --arg php_floor_strategy "$floor_strategy" \
    --arg php_floor_detected "$detected_floor" \
    --arg php_floor_effective "$effective_floor" \
    --argjson php_floor_target_compatible "$target_compat" \
    --arg d10_support "$d10_support" \
    --argjson verify_cores "$verify_cores_json" \
    --argjson has_composer_json "$has_composer" \
    --argjson bc_break "$bc_break" \
    --argjson rationale "$(arr_to_json ${rationale[@]+"${rationale[@]}"})" \
    --argjson warnings "$(arr_to_json ${warnings[@]+"${warnings[@]}"})" \
    --argjson suggested "$(arr_to_json ${suggested[@]+"${suggested[@]}"})" \
    '{
      strategy: $strategy,
      phase: $phase,
      current_core_version_requirement: ($current | select(. != "") // null),
      recommended_core_version_requirement: $req,
      composer_core_constraint: $composer,
      require_php: ($require_php | select(. != "") // null),
      version_bump: $version_bump,
      bc_break: $bc_break,
      php_target: $php_target,
      php_floor_strategy: $php_floor_strategy,
      php_floor_detected: ($php_floor_detected | select(. != "") // null),
      php_floor_effective: ($php_floor_effective | select(. != "") // null),
      php_floor_target_compatible: $php_floor_target_compatible,
      has_composer_json: $has_composer_json,
      d10_support: $d10_support,
      verify_cores: $verify_cores,
      rationale: $rationale,
      warnings: $warnings,
      suggested_remaining_tasks: $suggested
    }'
}
