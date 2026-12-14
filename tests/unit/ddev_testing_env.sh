#!/usr/bin/env bash
# templates/ddev-web-environment.yaml.tmpl survives DDEV: DDEV copies every
# web_environment entry between double quotes into its compose file without
# escaping it, so an entry must be a valid double-quoted scalar as it is (read
# here as a JSON string, the same syntax), and its JSON value valid JSON for the
# container. ddev_repair_testing_env repairs the line drupilot 1.1.0 and 1.2.0
# wrote, before ddev_ensure_running starts the project, and nothing else.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
# shellcheck source=../../scripts/lib/common.sh
. "$T_LIB"
TPL="$T_REPO/templates/ddev-web-environment.yaml.tmpl"
# entries FILE -> its web_environment entries as YAML reads them (plain or
# single-quoted, the two styles the template uses).
entries() { sed -n '/^web_environment:/,$p' "$1" | sed -n "s/^  - //p" | sed "s/^'\(.*\)'\$/\1/"; }
# composed FILE -> the entries as the container gets them; fails like DDEV does.
composed() { entries "$1" | sed 's/.*/"&"/' | jq -r . 2> /dev/null; }

assert_eq "every entry of the template is found" "$(entries "$TPL" | wc -l | tr -d ' ')" "$(sed -n '/^web_environment:/,$p' "$TPL" | grep -c '^  - ')"
assert_exit "every entry survives DDEV's double quotes" 0 composed "$TPL"
assert_eq "  and the filter configuration is the JSON core expects" \
  "$(composed "$TPL" | sed -n 's/^DRUPAL_DEPRECATION_FILTER_CONFIG=//p' | jq -c .)" '{"enableProjectIgnores":false,"enableDebugClassLoader":false}'

R="$T_TMP/bed"; F="$R/.ddev/config.testing.yaml"; mkdir -p "$R/.ddev"; printf 'name: bed\n' > "$R/.ddev/config.yaml"
old() { printf '%s\n' '# "quoted" comment' 'web_environment:' '  - SYMFONY_DEPRECATIONS_HELPER=disabled' \
  "  - 'DRUPAL_DEPRECATION_FILTER_CONFIG={\"enableProjectIgnores\":false,\"enableDebugClassLoader\":false}'"; }
old > "$F"
assert_eq "the 1.1.0 line does not survive them" "$(composed "$F" > /dev/null && echo ok || echo broken)" "broken"
# A ddev that is stopped until `ddev start`, which keeps the file it started with.
mkdir -p "$T_TMP/bin"
cat > "$T_TMP/bin/ddev" <<S
#!/bin/sh
case "\$1" in
  start) cp "$F" "$T_TMP/started"; : > "$T_TMP/up";;
  describe) if [ -f "$T_TMP/up" ]; then s=running; else s=stopped; fi; printf '{"raw":{"status":"%s"}}\n' "\$s";;
esac
S
chmod +x "$T_TMP/bin/ddev"
(PATH="$T_TMP/bin:$PATH"; ddev_ensure_running "$R") > /dev/null 2>&1
assert_eq "ddev_ensure_running repairs it before the start" "$(entries "$T_TMP/started" | sed -n 2p)" "$(entries "$TPL" | sed -n 2p)"
assert_eq "  and changes nothing else" "$(sed '$d' "$F")" "$(old | sed '$d')"
cp "$F" "$T_TMP/once"; ddev_repair_testing_env "$R" 2> /dev/null
assert_file_eq "a repaired file is left alone" "$F" "$T_TMP/once"
printf 'web_environment:\n  - MINE={"a":1}\n' > "$F"; cp "$F" "$T_TMP/mine"; ddev_repair_testing_env "$R" 2> /dev/null
assert_file_eq "and so is a developer's own value" "$F" "$T_TMP/mine"
assert_exit "a root without the file is fine" 0 ddev_repair_testing_env "$T_TMP"
assert_eq "ddev-up.sh repairs before its own start" \
  "$(grep -nE 'ddev_repair_testing_env|&& ddev start' "$T_REPO/scripts/env/ddev-up.sh" | sed 's/.*\(repair\).*/\1/; s/.*ddev start.*/start/' | tr '\n' ' ')" "repair start "
t_done
