#!/usr/bin/env bash
# The port-safety check cache-delete-all (site test acme115, 11.5 -> 12:
# drupal-rector rewrote invalidateAll() as deleteAll() in a class whose
# lastKnown() reads with get($cid, TRUE)), Docker-free:
# - deleteAll() in a file that reads with allow_invalid is found, a warning when
#   the port wrote it and info when it was already there;
# - deleteAll() with no such read, a get($cid) and a commented read are not.
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
PS="$T_REPO/scripts/analysis/check-port-safety.sh"
M="$T_TMP/m"; mkdir -p "$M/src"
printf 'name: M\ntype: module\ncore_version_requirement: ^11.5 || ^12\n' > "$M/m.info.yml"
cat > "$M/src/Catalog.php" <<'PHP'
<?php

namespace Drupal\m;

class Catalog {
  public function lastKnown(string $c): ?array {
    $item = $this->cache->get('m:' . $c, TRUE);
    return $item ? $item->data : NULL;
  }
  public function forget(): void {
    $this->cache->invalidateAll();
  }
}
PHP
cat > "$M/src/Plain.php" <<'PHP'
<?php

namespace Drupal\m;

class Plain {
  public function read(string $c) {
    // $this->cache->get($c, TRUE);
    return $this->cache->get($c);
  }
  public function clear(): void {
    $this->cache->deleteAll();
  }
}
PHP
( cd "$M" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.com commit -qm base )
# shellcheck source=../../scripts/lib/common.sh
( . "$T_LIB"; sed_inplace "$M/src/Catalog.php" -e 's/->invalidateAll()/->deleteAll()/' )
t_run "$T_SH" "$PS" --subject "$M" --checks cache-delete-all --json
assert_eq "the deleteAll() the port wrote next to get(\$cid, TRUE): a warning, nothing else" \
  "$T_RC|$(jq -c '[.findings[] | [.check, .file, .line, .severity, .introduced]]' "$T_OUT")" \
  '0|[["cache-delete-all","src/Catalog.php",11,"warn",true]]'
assert_match "  the message names the fix" "$(jq -r '.findings[0].message' "$T_OUT")" 'Cache::invalidateTags\(\) instead'
( cd "$M" && git -c user.name=t -c user.email=t@example.com commit -qam port )
t_run "$T_SH" "$PS" --subject "$M" --checks cache-delete-all --json
assert_eq "one that was there before the port: info" "$(jq -c '[.findings[] | .severity]' "$T_OUT")" '["info"]'
t_done
