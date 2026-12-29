#!/usr/bin/env bash
# config/catalog/hard-breaks.json, the jQuery categories (training run module
# 09, material_admin: $.isNumeric() broke on jQuery 4): each pattern, read
# from the catalog, matches the removed calls and not their look-alikes;
# .uniqueId() is no jQuery UI hard break (the PR #64 review: 11.4 still ships
# it, and lodash has its own).
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"
t_isolate
CAT="$T_REPO/config/catalog/hard-breaks.json"
ere() { jq -r --arg id "$1" '.entries[] | select(.id == $id) | .ere' "$CAT"; }
hits() { printf '%s\n' "$2" | grep -c -E -- "$(ere "$1")" || true; }

assert_eq "jquery4: the removed utilities match" \
  "$(hits jquery4 '$.isNumeric(x)
jQuery.trim(s)
$.isArray(a)
$.parseJSON(j)
$.isFunction(f)
$.type(v)
$.now()
jQuery.unique(list)')" "8"
assert_eq "  so do andSelf() and a minified library's calls (the site test El Fogon: flexslider, owl)" \
  "$(hits jquery4 '$(this).find("a").andSelf().hide();
i=a.camelCase("x");
if(e.isWindow(t)){}
b.items=a.isArray(c)?c:0;a.isFunction(g)&&g()')" "4"
assert_eq "  what jQuery 4 keeps does not" \
  "$(hits jquery4 '$.extend({}, a)
$.each(list, f)
Drupal.behaviors.x = {};
$.trimmed(s)
_.camelCase(s)
lodash.camelCase(s)
Array.isArray(x)
myLib.isNumeric(x)')" "0"
assert_eq "jquery_ui: .uniqueId() is not a hard break (core 11.4 still ships it in internal.jquery_ui), lodash's _.uniqueId() neither; the library names still match" \
  "$(hits jquery_ui '$(el).uniqueId();
var id = _.uniqueId('"'"'m-'"'"');
  - core/jquery.ui.dialog')" "1"
assert_eq "jquery4 is a *.js category, never blocking" "$(jq -c '.entries[] | select(.id == "jquery4") | [.globs, .blocking, .verified]' "$CAT")" '[["*.js"],false,true]'
assert_eq "twig3: spaceless, filter and for ... if, not a filter named so nor an if of its own" \
  "$(hits twig3 '{% spaceless %}
{% filter upper %}
{%- for i in 1..forum.depth if forum.depth > 0 -%}
{% for i in items|filter(i => i.on) %}{% if i.x %}
{% for iffy in gift.items %}
{% apply spaceless %}')" "3"
t_done
