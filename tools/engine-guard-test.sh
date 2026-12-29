#!/usr/bin/env sh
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
# engine-guard-test.sh: the refusals and the recoveries of engine/update.sh, one case each. Every case here fails when
# the line of the engine it is about is taken out (engine-flow-test.sh covers the normal course of an update).
#
#   tools/engine-guard-test.sh [path/to/update.sh]     exit 0 = all pass, 1 = a case failed
#   ENGINE_SH="busybox sh" tools/engine-guard-test.sh  run the engine under another shell
set -u
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
engine=${1:-$here/engine/update.sh}; run_sh=${ENGINE_SH:-sh}
W=$(mktemp -d) || exit 2; trap 'rm -rf "$W"' EXIT
M=$W/modules/m V=$W/state F=$W/feed U=$W/modules_update/m; pass=0 fail=0
ck() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
sha() { sha256sum "$1" | cut -d' ' -f1; }
blob() { cp "$1" "$F/blobs/$(sha "$1")"; }
feed() { printf '{"channel":"stable","delete":[],"files":[{"class":"live","enc":"raw","mode":"0644","path":"a.txt","sha256":"%s","size":4}],"key_id":"k","module":"m","schema":1,"version":%s}' "$(sha "$W/a")" "$1" >"$F/manifest.json"; }
setup() { # installed feed
	rm -rf "$M" "$V" "$F" "$U"; mkdir -p "$M/vdlu/keyring" "$V" "$F/blobs"; cp "$engine" "$M/vdlu/update.sh"
	printf 'id=m\nversionCode=%s\n' "$1" >"$M/module.prop"; echo old >"$M/a.txt"; echo new >"$W/a"; blob "$W/a"
	feed "$2"
	printf 'source=file://%s\nprofile=trusted\nchannel=stable\n' "$F" >"$V/config"
}
add() { # path file [class] : one more file in the feed
	blob "$2"; sed "s|}],\"key_id\"|},{\"class\":\"${3:-live}\",\"enc\":\"raw\",\"mode\":\"0644\",\"path\":\"$1\",\"sha256\":\"$(sha "$2")\",\"size\":$(wc -c <"$2" | tr -d ' ')}],\"key_id\"|" "$F/manifest.json" >"$F/m" && mv -f "$F/m" "$F/manifest.json"
}
prop() { printf 'id=m\nversionCode=%s\n' "$1" >"$W/prop"; add module.prop "$W/prop"; }
ed() { sed -i "$1" "$F/manifest.json"; }
signed_ok() { : >"$M/vdlu/keyring/k.pub"; echo 'exit 0' >"$M/vdlu/vdlu-verify"; }
hardened() { sed -i 's/profile=trusted/profile=hardened/' "$V/config"; }
run() { VDLU_DIR=$V MODULE_DIR=$M MODID=m $run_sh "$M/vdlu/update.sh" "$@" >"$W/out" 2>"$W/err"; }
state() { grep -o '"state":"[^"]*"' "$V/journal.json" 2>/dev/null | cut -d'"' -f4; }
there() { [ -e "$1" ] && echo yes || echo no; }
got() { cat "$1" 2>/dev/null; }

# ---- a manifest that is refused changes nothing
for bad in 's/"module":"m"/"module":"other"/' 's/"channel":"stable"/"channel":"canary"/' 's/"files"/"engine_min":99,"files"/' 's/"size":4/"size":134217729/' 's/"mode":"0644"/"mode":"0999"/' 's/"class":"live"/"class":"now"/' 's/"enc":"raw"/"enc":"xz"/'; do
	setup 1 2; ed "$bad"; run run; ck "refused: $bad" "$(state)/$(got "$M/a.txt")" ERROR/old
done
setup 1 2; ed 's|"path":"a.txt"|"path":"../out.txt"|'; run check; ck "path with ..: check" "$(grep -c check_failed "$W/out")" 1; run run; ck "path with ..: nothing written" "$(there "$W/modules/out.txt")" no
setup 1 2; echo keep >"$W/modules/keep"; ed 's|"delete":\[\]|"delete":["../keep"]|'; run run; ck "delete with ..: kept" "$(there "$W/modules/keep")" yes
setup 1 2; signed_ok; hardened; : >"$M/vdlu/keyring/low.pub"; echo key_id=other >>"$V/config"; run run; ck "key not in the allowlist" "$(state)/$(got "$M/a.txt")" ERROR/old
setup 1 2; signed_ok; echo 'exit 1' >"$M/vdlu/vdlu-verify"; sed -i 's/profile=trusted/profile=hardend/' "$V/config"; run run; ck "a profile with a typo is hardened" "$(state)/$(got "$M/a.txt")" ERROR/old
setup 1 2; echo old >"$M/vdlu/x"; echo n >"$W/x"; add vdlu/x "$W/x"; run run; ck "vdlu/ is never updated over the feed" "$(got "$M/vdlu/x")" old; ck "and the rest is" "$(got "$M/a.txt")" new
setup 1 2; mkdir -p "$W/ext"; ln -s "$W/ext" "$M/d"; echo n >"$W/x"; add d/x "$W/x"; run run; ck "a link out of the module is not followed" "$(there "$W/ext/x")" no
setup 1 2; mkdir -p "$M/real"; ln -s real "$M/d"; echo n >"$W/x"; add d/x "$W/x"; run run; ck "a link that stays in the module is followed" "$(got "$M/real/x")" n
setup 1 2; echo safe >"$W/ext/f"; ln -s "$W/ext/f" "$M/l"; echo n >"$W/x"; add l "$W/x"; run run; ck "a file link out of the module is not written through" "$(got "$W/ext/f")" safe
setup 1 2; ln -s "$W/ext" "$M/l"; ed 's/"delete":\[\]/"delete":["l\/f"]/'; run run; ck "delete[] does not reach through a link" "$(got "$W/ext/f")" safe
setup 1 2; echo bad >"$F/blobs/$(sha "$W/a")"; run run; ck "a blob with another hash" "$(state)/$(got "$M/a.txt")/$(grep -c 'fetch failed' "$V/journal.json")" ERROR/old/1

# ---- apply, back up, undo
setup 1 2; run run; ck "backup kept" "$(got "$V/rollback/2/a.txt")" old
setup 1 2; ed 's/"mode":"0644"/"mode":"0755"/'; run run; ck "mode of a changed file" "$(stat -c %a "$M/a.txt")" 755
setup 1 2; gzip -c "$W/a" >"$F/blobs/$(sha "$W/a").gz"; rm "$F/blobs/$(sha "$W/a")"; ed 's/"enc":"raw"/"enc":"gz"/'; run run; ck "gz blob" "$(got "$M/a.txt")" new
setup 1 2; echo f >"$M/b"; echo n >"$W/x"; add b/c "$W/x"; run run; ck "second file fails: the first goes back" "$(state)/$(got "$M/a.txt")" ERROR/old
setup 1 2; echo so >"$W/x"; add zygisk/a.so "$W/x"; mkdir -p "$V/staged"; echo f >"$V/staged/zygisk"; run run; ck "a file that cannot be staged: the live ones go back" "$(state)/$(got "$M/a.txt")" ERROR/old
rm -f "$V/staged/zygisk"; run run; run boot; ck "and the next run finishes" "$(state)/$(got "$M/a.txt")/$(got "$M/zygisk/a.so")" DONE/new/so
setup 1 2; echo so >"$W/x"; add zygisk/a.so "$W/x"; run run; ck "a .so marked live is staged" "$(state)/$(there "$M/zygisk/a.so")" PENDING_REBOOT/no
setup 1 2; echo x >"$M/gone"; ed 's/"delete":\[\]/"delete":["gone"]/'; run run; ck "delete: gone, with a backup" "$(there "$M/gone")/$(got "$V/rollback/2/gone")" no/x
setup 1 2; ed 's/"class":"live"/"class":"reboot"/; s/"delete":\[\]/"delete":["gone"]/'; echo x >"$M/gone"; run run; ck "delete waits for the reboot" "$(there "$M/gone")" yes; run boot; ck "delete after the reboot" "$(there "$M/gone")" no
setup 1 2; mkdir "$M/data"; echo mine >"$M/data/user.txt"; ed 's/"delete":\[\]/"delete":["data"]/'; run run; ck "delete never takes a directory" "$(state)/$(got "$M/data/user.txt")" DONE/mine

# ---- a version that only changes a mode
setup 1 2; prop 2; run run; feed 3; ed 's/"mode":"0644"/"mode":"0755"/'; prop 3; run run; ck "same bytes, new mode" "$(state)/$(stat -c %a "$M/a.txt")" DONE/755
setup 1 2; prop 2; run run; chmod 600 "$M/a.txt"; feed 3; prop 3; run run; ck "a mode the installer chose is kept" "$(stat -c %a "$M/a.txt")" 600

# ---- back to an older .zip, then forward again
older_zip() { echo old >"$M/a.txt"; rm -f "$M/new.sh"; printf 'id=m\nversionCode=1\n' >"$M/module.prop"; printf '{"files":[{"mode":"0644","path":"a.txt","sha256":"%s"}%s],"schema":1,"version":1}' "$(sha "$M/a.txt")" "${1:-}" >"$M/vdlu/baseline.json"; }
setup 1 2; prop 2; echo n >"$W/x"; add new.sh "$W/x"; run run; older_zip; run run; ck "a new file comes back after an older .zip" "$(state)/$(got "$M/new.sh")" DONE/n
rm -f "$M/new.sh"; feed 3; prop 3; add new.sh "$W/x"; run run; ck "a file an earlier engine lost is healed" "$(state)/$(got "$M/new.sh")" DONE/n
setup 1 2; prop 2; echo n >"$W/x"; add new.sh "$W/x"; older_zip ",{\"mode\":\"0644\",\"path\":\"new.sh\",\"sha256\":\"$(sha "$W/x")\"}"; run run; ck "what the installer pruned stays out" "$(state)/$(there "$M/new.sh")" DONE/no
setup 1 2; prop 2; echo n >"$W/x"; add bin/rclone "$W/x"; add bin/tool "$W/x"; printf '# lite\nbin/rclo*\n' >"$M/vdlu/omit"; run run; ck "a lite install stays lite" "$(state)/$(there "$M/bin/rclone")/$(there "$M/bin/tool")" DONE/no/yes
setup 1 2; echo o >"$W/x"; mkdir "$M/bin"; echo mine >"$M/bin/rclone"; add bin/rclone "$W/x"; echo 'bin/rclone' >"$M/vdlu/omit"; run run; ck "an omitted file that is there is updated" "$(got "$M/bin/rclone")" o

url() { grep -o 'updateJson=.*' "$M/module.prop"; }
full_prop() { printf 'id=m\nversionCode=%s\nupdateJson=https://h/full.json\n' "$1" >"$W/prop"; add module.prop "$W/prop"; }
setup 1 2; full_prop 2; printf 'id=m\nversionCode=1\nupdateJson=https://h/lite.json\n' >"$M/module.prop"; : >"$M/vdlu/omit"; run run; ck "a lite install keeps its update address" "$(state)/$(url)/$(grep -c 'versionCode=2' "$M/module.prop")" "DONE/updateJson=https://h/lite.json/1"
run run; ck "and is up to date" "$(state)/$(url)" "DONE/updateJson=https://h/lite.json"; feed 3; full_prop 3; run check; ck "a check counts only what changed" "$(grep -o '"fetch":[0-9]*' "$W/out")" '"fetch":1'
run run; ck "in the next version too" "$(state)/$(url)/$(grep -c 'versionCode=3' "$M/module.prop")" "DONE/updateJson=https://h/lite.json/1"
setup 1 2; full_prop 2; printf 'id=m\nversionCode=1\nupdateJson=https://h/old.json\n' >"$M/module.prop"; run run; ck "a full install follows the feed" "$(url)" "updateJson=https://h/full.json"

# ---- a .zip in modules_update
zip_of() { # the .zip as extracted, with the list of what it ships
	printf '{"files":[%s],"module":"m","version":1}' "$(cd "$M" && find . -type f | sed 's|^\./||; s|.*|{"path":"&","sha256":"0"}|' | tr '\n' ',' | sed 's/,$//')" >"$M/vdlu/baseline.json"
	mkdir -p "$U"; cp -a "$M/." "$U/"
}
setup 1 2; prop 2; zip_of; : >"$U/update"; run run; ck "a .zip live already: updated, and it cannot undo it" "$(state)/$(got "$M/a.txt")/$(there "$U")" DONE/new/no
setup 1 2; prop 2; zip_of; echo other >"$U/a.txt"; run run; ck "a .zip waiting for the reboot: the run waits" "$(state)/$(got "$M/a.txt")/$(there "$U")" DEFERRED/old/yes
setup 1 2; prop 2; zip_of; echo more >"$U/extra"; run run; ck "a .zip only partly live is waiting too" "$(state)/$(there "$U")" DEFERRED/yes
rm -rf "$U"; run run; ck "after the reboot the update goes on" "$(state)/$(got "$M/a.txt")" DONE/new
setup 1 2; prop 2; zip_of; rm "$U/a.txt"; run run; ck "a .zip still being extracted is left alone" "$(state)/$(there "$U")" DEFERRED/yes
setup 1 2; prop 2; zip_of; rm "$U/vdlu/baseline.json"; run run; ck "and so is one with no list yet" "$(state)/$(there "$U")" DEFERRED/yes
run status; ck "status says why it waits" "$(grep -c DEFERRED "$W/out")" 1

# ---- power cuts and a full disk
two_so() { setup 1 2; echo A >"$W/x"; echo B >"$W/y"; add zygisk/a.so "$W/x"; add zygisk/b.so "$W/y"; prop 2; run run; }
two_so; mkdir -p "$M/zygisk"; mv "$V/staged/zygisk/a.so.vdlu-new" "$M/zygisk/a.so"; run boot; ck "cut between two swaps: the boot goes on" "$(state)/$(got "$M/zygisk/a.so")$(got "$M/zygisk/b.so")" DONE/AB
two_so; zip_of; echo other >"$U/a.txt"; run run; ck "a .zip does not hide the update that waits for the reboot" "$(state)/$(grep -c '"target":2' "$V/journal.json")" PENDING_REBOOT/1
rm -rf "$U"
old_so() { setup 1 2; mkdir -p "$M/zygisk"; echo a >"$M/zygisk/a.so"; echo b >"$M/zygisk/b.so"; echo A >"$W/x"; echo B >"$W/y"; add zygisk/a.so "$W/x"; add zygisk/b.so "$W/y"; prop 2; run run; }
sos() { printf '%s' "$(got "$M/zygisk/a.so")$(got "$M/zygisk/b.so")"; }
no_room() { rm -rf "$V/rollback/2/zygisk"; mkdir -p "$V/rollback/2"; echo f >"$V/rollback/2/zygisk"; }    # no copy can be made there
old_so; no_room; run boot; ck "no room for the copies: nothing is swapped" "$(state)/$(sos)" ERROR/ab
rm -f "$V/rollback/2/zygisk"; run boot; ck "and the next boot finishes" "$(state)/$(sos)" DONE/AB
old_so; no_room; echo bad >"$V/staged/zygisk/b.so.vdlu-new"; run boot; rm -rf "$V/staged/zygisk" "$V/blobs"; : >"$V/staged/zygisk"; run run
ck "a library is never lost to a rollback" "$(there "$M/zygisk/a.so")$(there "$M/zygisk/b.so")" yesyes
setup 1 2; echo n >"$W/x"; add new.txt "$W/x"; echo so >"$W/y"; add zygisk/a.so "$W/y"; mkdir -p "$V/staged"; echo f >"$V/staged/zygisk"; run run
ck "a rollback takes away what the update created" "$(state)/$(there "$M/new.txt")$(got "$M/a.txt")" ERROR/noold
two_so; echo B3 >"$W/y"; ed "s|\"version\":2|\"version\":3|"; mkdir "$V/plan.tsv.tmp"; run run; ck "the plan of a newer version cannot be written: the pending one stays" "$(there "$V/target.json")" yes; rmdir "$V/plan.tsv.tmp" 2>/dev/null; run boot; ck "and finishes at the boot" "$(state)/$(got "$M/zygisk/b.so")" DONE/B
two_so; rm -f "$V/plan.count"; run boot; ck "cut while the plan was changing: rebuilt from the target" "$(state)/$(got "$M/zygisk/a.so")$(got "$M/zygisk/b.so")" DONE/AB
setup 1 2; mkdir -p "$V/lock.d"; : >"$V/lock.d/pid"; : >"$V/lock.d/boot"; touch -d "@$(($(date +%s) + 259200))" "$V/lock.d" 2>/dev/null; run run; ck "an empty lock from the future is nobody's" "$(state)/$(got "$M/a.txt")" DONE/new
stale() { setup 1 2; mkdir -p "$V/lock.d/taken.$1"; echo 999999 >"$V/lock.d/pid"; echo x >"$V/lock.d/boot"; }
stale other-boot; run run; ck "a takeover cut by a power loss blocks nobody after the restart" "$(state)/$(got "$M/a.txt")" DONE/new
stale "$(cat /proc/sys/kernel/random/boot_id)"; touch -d "@$(($(date +%s) + 259200))" "$V"/lock.d/taken.* 2>/dev/null; run run; ck "nor one dated in the future" "$(state)/$(got "$M/a.txt")" DONE/new
stale "$(cat /proc/sys/kernel/random/boot_id)"; run run; ck "a takeover going on now is respected" "$(grep -c busy "$W/err")/$(got "$M/a.txt")" 1/old
setup 1 2; cp "$V/config" "$M/vdlu/config.default"; : >"$V/config"; run run; ck "an empty config is seeded again" "$(state)/$(got "$M/a.txt")" DONE/new

# ---- a device with no curl: the wget of busybox, which takes short options only and always fails with 1
nocurl() { # what wget does
	setup 1 2; sed -i "s|^source=.*|source=https://h/m|" "$V/config"; mkdir -p "$W/bin"
	{ echo '#!/bin/sh'; echo 'for a; do case "$a" in --*) echo "wget: unrecognized option" >&2; exit 1 ;; esac; u=$a; done'; echo "$1"; } >"$W/bin/wget"; chmod 755 "$W/bin/wget"
	awk '{print} /^init_paths$/{print "CURL=; WGET=$FAKE_WGET"}' "$engine" >"$M/vdlu/update.sh"; export FAKE_WGET="$W/bin/wget"
}
nocurl "cat \"$F\${u#https://h/m}\""; run run; ck "no curl: updated through wget" "$(state)/$(got "$M/a.txt")" DONE/new
nocurl "echo \"wget: bad address 'h'\" >&2; exit 1"; run check; ck "no curl and no network: offline" "$(grep -o '"error":"[a-z_]*"' "$W/out")" '"error":"offline"'
nocurl 'echo "wget: server returned error: HTTP/1.1 404 Not Found" >&2; exit 1'; run check; ck "no curl, refused by the server: not offline, and it says why" "$(grep -o '"error":"[a-z_]*"' "$W/out")/$(grep -c 404 "$W/err")" '"error":"check_failed"/1'

# ---- the fetched curl
tool() { setup 1 2; signed_ok; mkdir -p "$V/.work"; printf '%s\n' "$1" >"$V/.work/tool.x86"; printf '{"files":[{"path":"x86/curl","sha256":"%s","size":5}],"key_id":"k"}' "$(sha "$V/.work/tool.x86")" >"$V/.work/tools-manifest.json"; }
tool '#!/bin/sh'; run install-tool x86; ck "curl: signed and running, adopted" "$(there "$V/tools/x86/curl")" yes
tool '#!/bin/sh'; echo 'exit 1' >"$M/vdlu/vdlu-verify"; run install-tool x86; ck "curl: bad signature, refused" "$(there "$V/tools/x86/curl")" no
tool '#!/bin/sh
exit 1'; run install-tool x86; ck "curl: does not run here, refused" "$(there "$V/tools/x86/curl")" no
echo "engine-guard-test: $pass passed, $fail failed"
[ "$fail" = 0 ]
