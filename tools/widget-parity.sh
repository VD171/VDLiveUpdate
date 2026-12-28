#!/system/bin/sh
# ======================================================================
#  VDLiveUpdate (VDLU)  ::  flashless, incremental module updates
#  A self-update engine for KernelSU/APatch/Magisk modules.
#
#  Copyright (C) 2026  VD171
#  SPDX-License-Identifier: Apache-2.0
#
#  Site           : https://vd171.ru
#  Site           : https://vd.priv8.ru
#  Site           : https://vd171.github.io/VD-Modules/
#  Source         : https://github.com/VD171/VDLiveUpdate
#  GitHub         : @VD171 https://github.com/VD171
#  XDA-Developers : @VD171 https://xdaforums.com/m/vd171.4699873/
#  Telegram       : @VD_Priv8 https://t.me/VD_Priv8
#  Channel        : @Priv8_VD https://t.me/Priv8_VD
#  Discord        : @VD.Priv8 https://discord.com/users/1296831918989639721
#  E-mail         : vd.priv8@pm.me
# ======================================================================
# widget-parity.sh, guard the single source of the VDLU WebUI widget.
#
# vdlu.js / vdlu.css and the vdlu-i18n/ translation set have ONE canonical copy:
# VDLiveUpdate/webui/. Every module that embeds the widget re-vendors those copies
# byte-for-byte, never edits its own in place. This finds every embedded copy in the
# sibling source tree and flags any that drift, so a stale widget is caught, not
# shipped. vdlu.js/css and vdlu-i18n/<lang>.js are compared; the keyring is "verify,
# do not copy" and is never touched here.
#
#   tools/widget-parity.sh [<module-dir>]         report, for one module or every one beside this repo; exit 1 on drift
#   tools/widget-parity.sh --fix <module-dir>     re-vendor the drifted copies of that module, and of no other
#   tools/widget-parity.sh --fix --all            the same for every module beside this repo
#   tools/widget-parity.sh --self-test
#
# Discovery is dynamic (no hardcoded module names): scans the parent of this repo.

set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
canon_dir="$here/webui"
search_root=$(CDPATH= cd -- "$here/.." && pwd)
usage() { echo "usage: widget-parity.sh [<module-dir>] | --fix <module-dir> | --fix --all | --self-test" >&2; exit 2; }

if [ "${1:-}" = "--self-test" ]; then
  st=$(mktemp -d) || exit 2; trap 'rm -rf "$st"' EXIT; w=""
  mkdir -p "$st/eng/tools" "$st/eng/webui/vdlu-i18n" "$st/m a/webroot/vdlu-i18n" "$st/m2/webroot/vdlu-i18n"
  cp "$0" "$st/eng/tools/w.sh"; for f in vdlu.js vdlu.css vdlu-i18n/pt.js; do
    echo new > "$st/eng/webui/$f"; echo old > "$st/m a/webroot/$f"; echo old > "$st/m2/webroot/$f"; done
  t() { want=$1; shift; sh "$st/eng/tools/w.sh" "$@" >/dev/null 2>&1; [ $? = "$want" ] || w="$w [$*]"; }
  is() { [ "$(cat "$st/$1/webroot/vdlu.js" "$st/$1/webroot/vdlu-i18n/pt.js" | sort -u)" = "$2" ] || w="$w $1-is-not-$2"; }
  t 1; t 1 "$st/m a"; t 2 --fix; t 2 --fxi; t 2 "$st/absent"; t 2 --fix "$st/absent"; t 2 --fix "$st/m a" extra; is "m a" old; is m2 old
  t 0 --fix "$st/m a"; is "m a" new; is m2 old; t 0 "$st/m a"; t 1
  t 0 --fix --all; is m2 new; t 0
  [ -z "$w" ] && { echo "SELF-TEST OK: --fix changes only the module it is given, and an argument it does not know is refused"; exit 0; }
  echo "SELF-TEST FAIL:$w"; exit 1
fi

fix=0; target=""
if [ "${1:-}" = "--fix" ]; then fix=1; shift; [ $# = 1 ] || usage; fi    # a write names what it writes to
[ $# -le 1 ] || usage
case "${1:-}" in --all) [ "$fix" = 1 ] || usage ;; -*) usage ;; ?*) target=$1 ;; esac
if [ -n "$target" ]; then
  [ -d "$target" ] || { echo "widget-parity: not a directory: $target" >&2; exit 2; }
  search_root=$(CDPATH= cd -- "$target" && pwd)
fi

drift=$(mktemp "${TMPDIR:-/tmp}/vdlu-parity.XXXXXX") || exit 2
trap 'rm -f "$drift"' EXIT

for name in vdlu.js vdlu.css; do
  canon="$canon_dir/$name"
  if [ ! -f "$canon" ]; then
    echo "MISSING canonical: $canon" >&2
    echo x >> "$drift"
    continue
  fi
  canon_sum=$(md5sum "$canon" | cut -d' ' -f1)
  find "$search_root" -name .git -prune -o -type f -name "$name" -print 2>/dev/null \
  | while IFS= read -r copy; do
      [ "$copy" = "$canon" ] && continue
      rel=${copy#"$search_root"/}
      if [ "$(md5sum "$copy" | cut -d' ' -f1)" = "$canon_sum" ]; then
        echo "OK    $rel"
      elif [ "$fix" = 1 ]; then
        cp -- "$canon" "$copy" && echo "FIXED $rel  (re-vendored from canonical)"
      else
        echo "DRIFT $rel"
        echo x >> "$drift"
      fi
    done
done

# the vdlu-i18n/ translation set: one canonical dir, vendored whole into each webroot/vdlu-i18n/.
if [ -d "$canon_dir/vdlu-i18n" ]; then
  for canon in "$canon_dir"/vdlu-i18n/*.js; do
    [ -f "$canon" ] || continue
    base=$(basename -- "$canon")
    canon_sum=$(md5sum "$canon" | cut -d' ' -f1)
    find "$search_root" -name .git -prune -o -type f -path "*/vdlu-i18n/$base" -print 2>/dev/null \
    | while IFS= read -r copy; do
        [ "$copy" = "$canon" ] && continue
        rel=${copy#"$search_root"/}
        if [ "$(md5sum "$copy" | cut -d' ' -f1)" = "$canon_sum" ]; then
          echo "OK    $rel"
        elif [ "$fix" = 1 ]; then
          cp -- "$canon" "$copy" && echo "FIXED $rel  (re-vendored from canonical)"
        else
          echo "DRIFT $rel"
          echo x >> "$drift"
        fi
      done
  done
fi

if [ -s "$drift" ]; then
  echo "--- vdlu webui widget + i18n: DRIFT found (--fix <module-dir> re-vendors) ---" >&2
  exit 1
fi
echo "--- vdlu webui widget + i18n: all copies match canonical ---"
