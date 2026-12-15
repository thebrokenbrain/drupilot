#!/usr/bin/env bash
# guard-contrib.sh (semi mode) tells a read from a write on Drupal.org's GitLab
# (site test acme115: it asked before a git clone and a curl GET of the API):
# a push, glab mr, an issue-fork remote, ssh, and a curl or wget that sends
# anything (a write method, a body, a form, an upload, also as combined short
# options) still ask; git clone or fetch, a curl GET of a file or of the API,
# with or without a token, and a local API do not.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
G="$T_REPO/hooks/scripts/guard-contrib.sh"
decision() {
  printf '{"tool_name":"Bash","tool_input":{"command":%s}}' "$(jq -Rn --arg c "$1" '$c')" \
    | env -u DRUPILOT_AUTONOMOUS DRUPILOT_CONTRIB_MODE=semi "$T_SH" "$G" 2> /dev/null \
    | jq -r '.hookSpecificOutput.permissionDecision // empty' 2> /dev/null
}
A="https://git.drupalcode.org/api/v4/projects/1/merge_requests"
asks=0; for c in "git push origin main" "glab mr create" "git remote add issue git@git.drupal.org:issue/x-1.git" "ssh git@git.drupal.org" \
  "curl -X POST $A" "curl -X post $A" "curl -sXPOST $A" "curl --request=PUT $A" "curl -d t=x $A" "curl -sd t=x $A" \
  "curl --data-binary @f $A" "curl -F a=b $A" "curl --json {} $A" "curl -sT f $A" "wget --post-data=a $A"; do
  [[ "$(decision "$c")" == "ask" ]] && asks=$((asks + 1)) || printf 'did not ask: %s\n' "$c" >&2
done
assert_eq "every write asks" "$asks" "15"
reads=0; for c in "git clone https://git.drupalcode.org/project/redirect.git /tmp/r" "git fetch git@git.drupal.org:issue/x-1.git" \
  "curl -s https://git.drupalcode.org/api/v4/projects/x/repository/commits" "curl -sf $A" "curl -sSfL $A" \
  "curl -s -H 'PRIVATE-TOKEN: t' https://git.drupalcode.org/api/v4/user" "curl -sLo /tmp/x.tgz https://git.drupalcode.org/project/x/-/archive/1.x/x.tgz" \
  "curl -s http://localhost:8025/api/v1/messages"; do
  [[ -z "$(decision "$c")" ]] && reads=$((reads + 1)) || printf 'asked: %s\n' "$c" >&2
done
assert_eq "no read asks" "$reads" "8"
t_done
