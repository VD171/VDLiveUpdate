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
# engine-flow-test.sh: runs engine/update.sh end to end on a file:// feed in a throwaway tree and checks that
# every command ends in the journal state the WebUI contract promises (docs/INTERFACES.md 4).
#
#   tools/engine-flow-test.sh [path/to/update.sh]     exit 0 = all pass, 1 = a case failed
#   ENGINE_SH="busybox sh" tools/engine-flow-test.sh  run the engine under another shell
#
# A hardened case stubs the signature check: it tests the version rules, not the crypto.
set -u
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
engine=${1:-$here/engine/update.sh}; run_sh=${ENGINE_SH:-sh}
W=$(mktemp -d) || exit 2; trap 'rm -rf "$W"' EXIT
M=$W/mod V=$W/state F=$W/feed; pass=0 fail=0
ck() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
setup() { # installed feed
	rm -rf "$M" "$V" "$F"; mkdir -p "$M/vdlu/keyring" "$V" "$F/blobs"; cp "$engine" "$M/vdlu/update.sh"
	printf 'id=m\nversionCode=%s\n' "$1" >"$M/module.prop"; echo old >"$M/a.txt"; echo new >"$W/a"
	h=$(sha256sum "$W/a" | cut -d' ' -f1); cp "$W/a" "$F/blobs/$h"
	printf '{"channel":"stable","delete":[],"files":[{"class":"live","enc":"raw","mode":"0644","path":"a.txt","sha256":"%s","size":4}],"key_id":"k","module":"m","schema":1,"version":%s}' "$h" "$2" >"$F/manifest.json"
	printf 'source=file://%s\nprofile=trusted\nchannel=stable\n' "$F" >"$V/config"
}
hardened() { sed -i 's/profile=trusted/profile=hardened/' "$V/config"; }
run() { VDLU_DIR=$V MODULE_DIR=$M MODID=m $run_sh "$M/vdlu/update.sh" "$@" >"$W/out" 2>"$W/err"; }
reboot_class() { sed -i 's/"class":"live"/"class":"reboot"/' "$F/manifest.json"; }
state() { grep -o '"state":"[^"]*"' "$V/journal.json" 2>/dev/null | cut -d'"' -f4; }
there() { [ -e "$1" ] && echo yes || echo no; }

setup 1 2; run check; ck "check: one JSON line" "$(grep -c '"update":true' "$W/out")" 1; ck "check: lock released" "$(there "$V/lock.d")" no; ck "check: changes nothing" "$(cat "$M/a.txt")" old
setup 1 2; run run; ck "update: applied" "$(cat "$M/a.txt")" new; ck "update: DONE" "$(state)" DONE
setup 2 2; run run; ck "same version: DONE" "$(state)" DONE; ck "same version: untouched" "$(cat "$M/a.txt")" old
setup 3 2; hardened; : >"$M/vdlu/keyring/k.pub"; echo 'exit 0' >"$M/vdlu/vdlu-verify"; run run; ck "ahead of the feed: DONE" "$(state)" DONE; ck "ahead of the feed: untouched" "$(cat "$M/a.txt")" old
setup 3 2; run run; ck "ahead of the feed, trusted: DONE" "$(state)" DONE; ck "ahead of the feed, trusted: untouched" "$(cat "$M/a.txt")" old; run boot; ck "ahead of the feed, trusted: boot leaves it" "$(cat "$M/a.txt")" old
run check; ck "ahead of the feed, trusted: check says so" "$(grep -c '"ahead":true' "$W/out")" 1
for prop in 'id=m' ''; do
	setup 1 2; echo "$prop" >"$M/module.prop"; run run; ck "installed version unreadable: ERROR" "$(state)/$(cat "$M/a.txt")" ERROR/old
done
setup 1 2; hardened; run run; ck "unsigned: ERROR" "$(state)" ERROR; ck "unsigned: untouched" "$(cat "$M/a.txt")" old
setup 1 2; rm "$F/manifest.json"; run run; ck "no manifest: ERROR" "$(state)" ERROR; run boot; ck "no manifest: boot leaves no journal" "$(there "$V/journal.json")" no
setup 1 2; : >"$V/cancel"; run run; ck "cancel: stops" "$(cat "$M/a.txt")" old; ck "cancel: consumed" "$(there "$V/cancel")" no; run run; ck "cancel: the next run completes" "$(cat "$M/a.txt")" new
setup 1 2; : >"$V/cancel"; run boot; ck "stale cancel: boot applies anyway" "$(cat "$M/a.txt")" new
setup 1 2; : >"$W/busy"; echo "apply_busy_file=$W/busy" >>"$V/config"; run run; ck "module busy: DEFERRED" "$(state)" DEFERRED; rm "$W/busy"; run resume; ck "module busy: resume applies" "$(cat "$M/a.txt")" new
setup 1 2; run resume; ck "nothing to resume: DONE" "$(state)" DONE; ck "nothing to resume: untouched" "$(cat "$M/a.txt")" old
# an update waiting for the reboot when a newer one is published
newer() { echo newest >"$W/n"; nh=$(sha256sum "$W/n" | cut -d' ' -f1); [ "$1" = blob ] && cp "$W/n" "$F/blobs/$nh"; sed -i "s/$(sha256sum "$W/a" | cut -d' ' -f1)/$nh/; s/\"size\":4/\"size\":7/; s/\"version\":2/\"version\":3/" "$F/manifest.json"; }
setup 1 2; reboot_class; run run; newer blob; run run; run boot; ck "newer feed over a pending swap: one reboot" "$(state)/$(cat "$M/a.txt")" DONE/newest
setup 1 2; reboot_class; run run; newer noblob; run run; ck "newer feed that cannot be fetched: the pending one stays" "$(state)" PENDING_REBOOT; run boot; ck "and still finishes at boot" "$(state)/$(cat "$M/a.txt")" DONE/new
# two ABIs in use: a 64-bit device that also runs 32-bit apps. Only the library the
# system loads (zygisk/) is needed twice.
abis() { # abilist [full = 32-bit programs are present in bin/ too]
	full=${2:-}
	setup 1 2; mkdir -p "$M/zygisk" "$M/bin/arm64-v8a" "$M/bin/armeabi-v7a" "$W/abin"; [ -z "$full" ] || echo old >"$M/bin/armeabi-v7a/t"; echo old | tee "$M/zygisk/arm64-v8a.so" "$M/zygisk/armeabi-v7a.so" >"$M/bin/arm64-v8a/t"
	printf '#!/bin/sh\ncase "$1" in ro.product.cpu.abi) echo arm64-v8a ;; ro.product.cpu.abilist) echo %s ;; esac\n' "$1" >"$W/abin/getprop"; chmod 755 "$W/abin/getprop"
	add=''; for t in "zygisk/arm64-v8a.so reboot" "zygisk/armeabi-v7a.so reboot" "zygisk/x86_64.so reboot" "bin/arm64-v8a/t live" "bin/armeabi-v7a/t live" "bin/x86/t live"; do
		set -- $t; echo "n $1" >"$W/x"; h=$(sha256sum "$W/x" | cut -d' ' -f1); cp "$W/x" "$F/blobs/$h"
		add="$add,{\"class\":\"$2\",\"enc\":\"raw\",\"mode\":\"0644\",\"path\":\"$1\",\"sha256\":\"$h\",\"size\":$(wc -c <"$W/x" | tr -d ' ')}"
	done
	sed "s|}],\"key_id\"|}$add],\"key_id\"|" "$F/manifest.json" >"$F/m" && mv -f "$F/m" "$F/manifest.json"
	(PATH="$W/abin:$PATH"; export PATH; run run; run boot)
	echo "$(cat "$M/zygisk/arm64-v8a.so")|$(cat "$M/zygisk/armeabi-v7a.so")|$(cat "$M/bin/arm64-v8a/t")|$(cd "$M"; ls -d bin/armeabi-v7a/* zygisk/x86_64.so bin/x86 2>/dev/null | tr '\n' ' ')$([ -z "$full" ] || echo "|$(cat "$M/bin/armeabi-v7a/t")")"
}
ck "two ABIs in use: both libraries updated, pruned dirs stay out" "$(abis arm64-v8a,armeabi-v7a,armeabi)" "n zygisk/arm64-v8a.so|n zygisk/armeabi-v7a.so|n bin/arm64-v8a/t|"
ck "two ABIs in use: 32-bit programs left in bin/ are not fetched" "$(abis arm64-v8a,armeabi-v7a,armeabi full)" "n zygisk/arm64-v8a.so|n zygisk/armeabi-v7a.so|n bin/arm64-v8a/t|bin/armeabi-v7a/t |old"
ck "64-bit only device: the other ABI is left alone" "$(abis arm64-v8a)" "n zygisk/arm64-v8a.so|old|n bin/arm64-v8a/t|"
# SELinux label of a swapped file. On a device the real labels are used; elsewhere stat %C and chcon are simulated, with
# the label kept per inode (a rename carries it, as on a real system) and "state" for anything not labelled yet.
label() { PATH="$LP" stat -c %C "$1" 2>/dev/null; }
LP=$PATH; setup 1 2; reboot_class; new=''
if [ "$(getenforce 2>/dev/null)" = Enforcing ] || [ "$(getenforce 2>/dev/null)" = Permissive ]; then
	for t in system_file shell_data_file user_home_t; do
		new=$(label "$M/a.txt" | awk -F: -v t="$t" 'NF>=4{$3=t} 1' OFS=:)
		[ "$new" != "$(label "$M/a.txt")" ] && chcon "$new" "$M/a.txt" 2>/dev/null && break; new=''
	done
else
	mkdir -p "$W/sel/labels"; real=$(command -v stat); new=u:object_r:module:s0
	printf '#!/bin/sh\n[ "$1 $2" = "-c %%C" ] || exec %s "$@"\n[ -e "$3" ] || exit 1\ncat "%s/labels/$(%s -c %%i "$3")" 2>/dev/null || echo u:object_r:state:s0\n' "$real" "$W/sel" "$real" >"$W/sel/stat"
	printf '#!/bin/sh\necho "$1" >"%s/labels/$(%s -c %%i "$2")"\n' "$W/sel" "$real" >"$W/sel/chcon"
	chmod 755 "$W/sel/stat" "$W/sel/chcon"; LP="$W/sel:$PATH"; PATH="$LP" chcon "$new" "$M/a.txt"
fi
if [ -n "$new" ]; then
	(PATH="$LP"; export PATH; run run; run boot); ck "swapped file keeps the SELinux label" "$(cat "$M/a.txt") $(label "$M/a.txt")" "new $new"
else echo "SKIP swapped file label: no label can be set on a test file here"; fi
setup 1 2; mkdir "$V/lock.d"; echo $$ >"$V/lock.d/pid"; run run; ck "live lock: left alone" "$(cat "$M/a.txt")" old
echo other-boot >"$V/lock.d/boot"; run run; ck "lock from an earlier boot: recovered" "$(cat "$M/a.txt")" new

# permissions: run the way a root manager does, with umask 0
wide() { find "$M" "$V" \( -type f -o -type d \) -perm /022 2>/dev/null | wc -l | tr -d ' '; }
setup 1 2; mkdir "$M/old"; echo x >"$M/old/f"; chmod 777 "$M/old"; chmod 666 "$M/old/f" "$V/config"; ln -s "$W/a" "$M/link"; chmod 666 "$W/a"
(umask 0; run run); ck "umask 0: nothing left world-writable" "$(cat "$M/a.txt")/$(wide)" new/0
ck "umask 0: a symlink target is not touched" "$(stat -c %a "$W/a")" 666; chmod 644 "$W/a"
# transactions cut short or stranded
setup 1 2; cp "$F/manifest.json" "$V/target.json"; run boot; ck "target without a plan: rebuilt" "$(cat "$M/a.txt")" new
setup 1 2; mv "$F/blobs" "$F/gone"; run run; ck "blob missing: ERROR" "$(state)" ERROR; mv "$F/gone" "$F/blobs"
mv "$F" "$F.v2"; setup 1 3; rm -rf "$F.v2"; run run; ck "newer feed after a failed download: applied" "$(state)/$(cat "$M/a.txt")" DONE/new
setup 3 2; hardened; : >"$M/vdlu/keyring/k.pub"; echo 'exit 0' >"$M/vdlu/vdlu-verify"; echo '{"version":9}' >"$V/current.json"; sed -i 's/"version":2/"version":5/' "$F/manifest.json"; run check; ck "older reinstall: update offered again" "$(grep -c '"update":true' "$W/out")" 1
setup 1 2; mv "$F/blobs" "$F/gone"; run run; mv "$F/gone" "$F/blobs"; run resume; ck "resume after a failed download: applied" "$(state)/$(cat "$M/a.txt")" DONE/new
two_files() { # adds a live module.prop and a reboot-class z.so to the feed (no python: this also runs on a device)
	printf 'id=m\nversionCode=2\n' >"$W/f1"; echo 'new so' >"$W/f2"; add=''
	for t in "$W/f1 module.prop live" "$W/f2 z.so reboot"; do
		set -- $t; h=$(sha256sum "$1" | cut -d' ' -f1); cp "$1" "$F/blobs/$h"
		add="$add,{\"class\":\"$3\",\"enc\":\"raw\",\"mode\":\"0644\",\"path\":\"$2\",\"sha256\":\"$h\",\"size\":$(wc -c <"$1" | tr -d ' ')}"
	done
	sed "s|}],\"key_id\"|}$add],\"key_id\"|" "$F/manifest.json" >"$F/m" && mv -f "$F/m" "$F/manifest.json"
}
setup 1 2; echo old >"$M/z.so"; two_files; run run; so=$(sha256sum "$V/staged/z.so.vdlu-new" | cut -d' ' -f1); rm -f "$V/staged/z.so.vdlu-new" "$V/blobs/$so"; mv "$F/blobs/$so" "$W/so"
sed -i 's/	staged	/	pending	/' "$V/plan.tsv"; sed -i 's/PENDING_REBOOT/APPLYING/' "$V/journal.json"; run run; ck "half applied, download fails: ERROR" "$(state)" ERROR
mv "$W/so" "$F/blobs/$so"; run run; run boot; ck "half applied, then resumed: the .so lands" "$(state)/$(cat "$M/z.so")" "DONE/new so"
setup 1 2; echo old >"$M/z.so"; two_files; run run; : >"$V/plan.tsv"; run boot; ck "plan cut short: rebuilt, nothing skipped" "$(state)/$(cat "$M/z.so")" "DONE/new so"
# half applied with the .so still to come: module.prop is live at 2, its blob is gone
half() { setup 1 2; echo old >"$M/z.so"; two_files; so=$(sha256sum "$W/f2" | cut -d' ' -f1); run run; rm -f "$V/staged/z.so.vdlu-new" "$V/blobs/$so"; mv "$F/blobs/$so" "$W/so"; sed -i 's/	staged	/	pending	/' "$V/plan.tsv"; sed -i 's/PENDING_REBOOT/APPLYING/' "$V/journal.json"; run run; }
half; sed -i 's/"version":2}/"version":3}/; s/"version":2,/"version":3,/' "$F/manifest.json"; cp "$W/so" "$F/blobs/$so"; run run; run boot; ck "half applied, feed moved on: followed" "$(state)/$(cat "$M/z.so")/$(grep -o '"version":[0-9]*' "$V/current.json")" 'DONE/new so/"version":3'
half; rm "$V/plan.tsv"; run run; ck "half applied, plan rebuilt, blob still gone: ERROR" "$(state)/$(cat "$M/z.so")" ERROR/old
setup 1 2; echo old >"$M/z.so"; two_files; run run; rm -f "$V/plan.count"; : >"$V/plan.tsv"; run boot; ck "plan cut short by an older engine: rebuilt" "$(state)/$(cat "$M/z.so")" "DONE/new so"
setup 1 2; echo old >"$M/z.so"; two_files; run run; rm "$V/plan.tsv"; rm -rf "$V/blobs"; mkdir "$V/blobs"; sed -i 's|^source=.*|source=https://invalid.invalid/f|' "$V/config"; mkdir -p "$W/bin"; printf '#!/bin/sh\nexit 2\n' >"$W/bin/ip"; chmod 755 "$W/bin/ip"
(PATH="$W/bin:$PATH"; export PATH; run boot); ck "plan rebuilt offline: the staged file still lands" "$(state)/$(cat "$M/z.so")" "DONE/new so"
setup 1 2; reboot_class; run run; ck "reboot class: staged" "$(state)/$(cat "$M/a.txt")" PENDING_REBOOT/old
echo bad >"$V/staged/a.txt.vdlu-new"; run boot; ck "corrupt staged file: not swapped" "$(state)/$(cat "$M/a.txt")" ERROR/old
run run; run boot; ck "corrupt staged file: fetched again" "$(state)/$(cat "$M/a.txt")" DONE/new
setup 1 2; reboot_class; run run; sed -i 's|^source=.*|source=https://invalid.invalid/f|' "$V/config"; mkdir -p "$W/bin"; printf '#!/bin/sh\nexit 2\n' >"$W/bin/ip"; chmod 755 "$W/bin/ip"
(PATH="$W/bin:$PATH"; export PATH; run boot); ck "reboot swap needs no network" "$(state)/$(cat "$M/a.txt")" DONE/new

# the boot hook the QUICKSTART tells adopters to copy, run as written. auto_on_reboot=0 stops the engine from LOOKING
# for updates at boot, never from finishing one the user already asked for (a staged .so would wait forever).
hook() { # [auto_on_reboot value]
	[ -z "${1:-}" ] || echo "auto_on_reboot=$1" >>"$V/config"
	awk '/^# <module>\/post-fs-data.sh/{p=1} /^```/{p=0} p' "$here/docs/QUICKSTART.md" | sed "s|^MODDIR=.*|MODDIR=$M|; s|MODID=<module>|MODID=m|; s|VDLU_DIR=/data/adb/<module>/vdlu|VDLU_DIR=$V|; s|^\([[:space:]]*\)sh \"|\1$run_sh \"|" >"$M/post-fs-data.sh"
	echo wait >>"$M/post-fs-data.sh"    # the engine is a child of the hook: look at the result only once it has ended
	$run_sh "$M/post-fs-data.sh" >"$W/out" 2>"$W/err"
}
setup 1 2; hook 0; ck "hook, auto off: no update is fetched" "$(cat "$M/a.txt")" old
setup 1 2; hook 1; ck "hook, auto on: updates" "$(cat "$M/a.txt")" new
setup 1 2; reboot_class; run run; newer blob; hook 0; ck "hook, auto off: the pending swap finishes, on its own version" "$(state)/$(cat "$M/a.txt")" DONE/new
setup 1 2; reboot_class; run run; sed -i 's/"state":"PENDING_REBOOT"/"state":"APPLIED_LIVE"/' "$V/journal.json"; hook 0; ck "hook, auto off: a swap cut by a power loss finishes" "$(state)/$(cat "$M/a.txt")" DONE/new
setup 1 2; reboot_class; run run; sed -i 's/"phase":"commit","state":"PENDING_REBOOT"/"phase":"fetch","state":"ERROR"/' "$V/journal.json"; newer blob; hook 0; ck "hook, auto off: a failed update waits for the user" "$(state)/$(cat "$M/a.txt")" ERROR/old
for lost in target plan; do   # the staged update is gone at boot: a newer .zip was installed, or its plan cannot be rebuilt
	setup 1 2; reboot_class; run run; newer blob
	if [ "$lost" = target ]; then sed -i 's/=1$/=3/' "$M/module.prop"; sed -i 's/"version":3/"version":4/' "$F/manifest.json"; else rm "$V/plan.tsv"; echo broken | tee "$V/target.json" >"$V/target.bak"; fi
	hook 0; ck "hook, auto off: a lost $lost is not a reason to fetch" "$(cat "$M/a.txt")/$(there "$V/lock.d")" old/no
done
setup 1 2; run boot; ck "boot without the option in the config: updates" "$(cat "$M/a.txt")" new

# damage and changes between the update and the reboot. pend: a.txt and module.prop are live at 2, z.so waits for the boot
pend() { setup 1 2; echo old >"$M/z.so"; two_files; run run; }
res() { echo "$(state)/$(cat "$M/a.txt")/$(cat "$M/z.so")"; }
half_file() { head -c 60 "$V/$1" >"$W/half"; cp "$W/half" "$V/$1"; }    # what a power loss leaves
pend; echo edited >"$M/a.txt"; run boot; ck "file edited before the reboot: kept, the update finishes" "$(res)" "DONE/edited/new so"
pend; echo 'description=on' >>"$M/module.prop"; run boot; ck "module.prop rewritten by the module: the update finishes" "$(res)/$(grep -c '^description=on' "$M/module.prop")" "DONE/new/new so/1"
pend; echo edited >"$M/a.txt"; echo bad >"$V/staged/z.so.vdlu-new"; run boot; run run; run boot; ck "edited, and the staged file is corrupt: the edit survives the second try" "$(res)" "DONE/edited/new so"
pend; : >"$M/a.txt"; run boot; ck "file emptied by a power loss: restored" "$(res)" "DONE/new/new so"
pend; head -c 4 /dev/zero >"$M/a.txt"; : >"$M/module.prop"; run boot; ck "files zeroed by a power loss, module.prop too: restored" "$(res)/$(grep -c versionCode=2 "$M/module.prop")" "DONE/new/new so/1"
pend; rm "$M/a.txt"; rm -rf "$V/blobs"; run boot; ck "file lost and not cached: ERROR, nothing undone" "$(state)/$(cat "$M/z.so")/$(grep -c versionCode=2 "$M/module.prop")" ERROR/old/1; run run; run boot; ck "and the next run fetches it" "$(res)" "DONE/new/new so"
pend; printf 'id=m\nversionCode=1\n' >"$M/module.prop"; echo old >"$M/a.txt"; echo auto_on_reboot=0 >>"$V/config"; run boot; ck "older .zip installed over a pending update: respected" "$(cat "$M/a.txt")/$(cat "$M/z.so")/$(there "$V/target.json")" old/old/no
pend; half_file target.json; run boot; ck "target cut short: restored from its copy" "$(res)" "DONE/new/new so"; ck "and the installed manifest is whole" "$(cmp -s "$V/current.json" "$F/manifest.json" && echo yes)" yes
pend; : >"$V/target.json"; rm "$V/plan.tsv"; run boot; ck "target and plan lost: the .so still lands" "$(res)" "DONE/new/new so"
pend; half_file target.json; half_file target.bak; echo auto_on_reboot=0 >>"$V/config"; run boot; ck "both copies lost, option off: waits" "$(cat "$M/z.so")" old
run check; ck "and check does not say up to date" "$(grep -c '"update":true' "$W/out")" 1; run run; run boot; ck "and the same version is finished" "$(res)/$(there "$V/repair")" "DONE/new/new so/no"
echo edited >"$M/a.txt"; run run; ck "only once: that version is never applied over itself again" "$(cat "$M/a.txt")" edited
pend; rm "$V/target.bak"; run boot; ck "pending update left by an older engine: no copy needed" "$(res)" "DONE/new/new so"
pend; sed -i 's/=2$/=3/' "$M/module.prop"; run boot; ck "newer .zip installed over it: dropped" "$(cat "$M/z.so")/$(there "$V/target.bak")" old/no
setup 1 2; echo old >"$M/z.so"; two_files; echo new >"$M/a.txt"; : >"$W/busy"; echo "apply_busy_file=$W/busy" >>"$V/config"; run run; echo changed >"$M/a.txt"; rm "$W/busy"; run run; run run; run boot; ck "file changed while the update was on hold: later runs are not stuck" "$(res)" "DONE/new/new so"
# a disk that fills up while a file is written: this cp leaves 9 bytes and fails, for the file named in $FULL
mkdir -p "$W/full"; printf '#!/bin/sh\nfor d in "$@"; do :; done\ncase "$d" in *"$FULL") echo truncated | head -c 9 >"$d"; exit 1 ;; esac\nPATH=%s\nexec cp "$@"\n' "'$PATH'" >"$W/full/cp"; chmod 755 "$W/full/cp"
# In a subshell: the mksh of Android 11 and older keeps an assignment made before a function call after it returns.
full() { (FULL="$1"; PATH="$W/full:$PATH"; export FULL PATH; run "$2"); }
# The failure is staged by a cp that comes first in PATH. A shell that runs its own cp whatever PATH says (busybox in
# standalone mode) cannot be made to fail this way: there the disk-full cases are skipped, and said so.
shim=no; (FULL=probe; export FULL; PATH="$W/full:$PATH" $run_sh -c 'cp /dev/null "$1"' x "$W/probe" 2>/dev/null) || shim=yes
[ "$shim" = yes ] || echo "SKIP the disk-full cases: this shell runs its own cp"
if [ "$shim" = yes ]; then
setup 1 2; echo '{"version":1}' >"$V/current.json"; full current.json.tmp run; ck "disk full at the end: the old record stays whole" "$(cat "$M/a.txt")/$(cat "$V/current.json")/$(there "$V/current.json.tmp")" 'new/{"version":1}/no'
for f in target.json.tmp target.bak.tmp plan.tsv.tmp; do
	setup 1 2; full $f run; ck "disk full writing $f: nothing applied" "$(state)/$(cat "$M/a.txt")/$(there "$V/target.json")" ERROR/old/no; run run; ck "and the next run completes" "$(cat "$M/a.txt")" new
done
pend; half_file target.json; full target.json.tmp boot; run run; run boot; ck "disk full while restoring the target: finished later" "$(res)" "DONE/new/new so"
fi
# a manifest written by hand: fields the producer always writes may be absent
setup 1 2; sed -i 's/"class":"live",//' "$F/manifest.json"; run run; ck "no class in the manifest: applied with the derived one" "$(state)/$(cat "$M/a.txt")" DONE/new
setup 1 2; sed -i 's/"class":"live",//; s/"path":"a.txt"/"path":"zygisk\/a.so"/' "$F/manifest.json"; run run; ck "no class, a path that needs the reboot: staged" "$(state)/$(there "$V/staged/zygisk/a.so.vdlu-new")" PENDING_REBOOT/yes
setup 1 2; sed -i 's/"sha256":"[0-9a-f]*",//' "$F/manifest.json"; run run; ck "no sha256: the manifest is rejected" "$(state)/$(cat "$M/a.txt")/$(there "$V/current.json")" ERROR/old/no
setup 1 2; sed -i 's/"path":"a.txt",//' "$F/manifest.json"; run run; ck "no path: the manifest is rejected" "$(state)/$(there "$V/current.json")" ERROR/no
setup 1 2; sed -i 's/"path":"a.txt"/"path":""/' "$F/manifest.json"; run check; ck "empty path: check does not call it up to date" "$(grep -c check_failed "$W/out")" 1
# the blob cache lives as long as its transaction
count() { ls "$1" 2>/dev/null | wc -l | tr -d ' '; }
setup 1 2; run run; ck "blob cache: emptied once the update is done" "$(state)/$(count "$V/blobs")" DONE/0
setup 1 2; reboot_class; run run; ck "blob cache: kept while the update waits for the reboot" "$(state)/$(count "$V/blobs")" PENDING_REBOOT/1; run boot; ck "and emptied after the boot" "$(state)/$(count "$V/blobs")" DONE/0
setup 2 2; mkdir -p "$V/blobs"; echo junk >"$V/blobs/left"; run run; ck "blob cache: an up-to-date run leaves nothing behind" "$(count "$V/blobs")" 0
# a lock left by a killed engine whose pid now belongs to another process
sleep 300 & other=$!
setup 1 2; mkdir "$V/lock.d"; cat /proc/sys/kernel/random/boot_id >"$V/lock.d/boot"; echo "$other" >"$V/lock.d/pid"; echo 1 >"$V/lock.d/start"; run run
ck "lock: a pid reused by another process does not hold it" "$(state)/$(cat "$M/a.txt")" DONE/new
setup 1 2; mkdir "$V/lock.d"; cat /proc/sys/kernel/random/boot_id >"$V/lock.d/boot"; echo "$other" >"$V/lock.d/pid"; s=$(cat /proc/$other/stat); s=${s##*) }; set -- $s; echo "${20}" >"$V/lock.d/start"; run run
ck "lock: the living holder keeps it" "$(grep -c busy "$W/err")/$(cat "$M/a.txt")" 1/old
rm -f "$V/lock.d/start"; run run; ck "lock: written by an older engine (no start time), a living pid keeps it" "$(grep -c busy "$W/err")" 1
kill "$other" 2>/dev/null; rm -rf "$V/lock.d"

# status on a journal left by a run that died before it had a plan
dead='{"target":0,"from":1,"phase":"diff","state":"DIFFING","updated":"2026-01-01T00:00:00Z"}'
setup 1 2; echo "$dead" >"$V/journal.json"; run status; ck "status: a dead DIFFING placeholder reads as idle" "$(cat "$W/out")/$(there "$V/lock.d")" '{"state":"idle"}/no'
before=$(ls -A "$V" | tr '\n' ' '); run status; ck "status: only reads" "$(ls -A "$V" | tr '\n' ' ')" "$before"
sleep 300 & other=$!
setup 1 2; echo "$dead" >"$V/journal.json"; mkdir "$V/lock.d"; cat /proc/sys/kernel/random/boot_id >"$V/lock.d/boot"; echo "$other" >"$V/lock.d/pid"; run status
ck "status: a run that is alive keeps its DIFFING" "$(grep -c DIFFING "$W/out")/$(there "$V/lock.d")" 1/yes
kill "$other" 2>/dev/null; rm -rf "$V/lock.d"
setup 1 2; echo '{"target":0,"from":1,"phase":"diff","state":"ERROR","error":"offline","updated":"x"}' >"$V/journal.json"; run status; ck "status: a failure before the plan is still told" "$(grep -c offline "$W/out")" 1

# a pending update whose plan cannot be rebuilt (no space left) is kept, never dropped
if [ "$shim" = yes ]; then
setup 1 2; echo old >"$M/z.so"; two_files; run run; : >"$V/plan.tsv"; full plan.tsv.tmp boot    # the disk is full when the plan is written back
ck "plan cannot be rebuilt: the pending update stays" "$(there "$V/target.json")/$(there "$V/staged/z.so.vdlu-new")/$(cat "$M/z.so")" yes/yes/old
unset FULL; run boot; ck "and finishes once it can" "$(state)/$(cat "$M/z.so")" "DONE/new so"
fi
# the lock: only its owner releases it, and a stale one is taken by a single caller
sleep 300 & other=$!
setup 1 2; mkdir "$V/lock.d"; cat /proc/sys/kernel/random/boot_id >"$V/lock.d/boot"; echo "$other" >"$V/lock.d/pid"; run run
ck "lock: a busy run leaves the holder's lock alone" "$(grep -c busy "$W/err")/$(cat "$V/lock.d/pid")" "1/$other"
kill "$other" 2>/dev/null; wait "$other" 2>/dev/null
n=0; r=0; while [ "$r" -lt 12 ]; do r=$((r + 1))
	setup 1 2; mkdir "$V/lock.d"; cat /proc/sys/kernel/random/boot_id >"$V/lock.d/boot"; echo "$other" >"$V/lock.d/pid"
	for k in 1 2 3; do (VDLU_DIR=$V MODULE_DIR=$M MODID=m $run_sh "$M/vdlu/update.sh" run >"$W/o$k" 2>"$W/e$k"; echo $? >"$W/rc$k") & done; wait
	[ "$(state)/$(cat "$M/a.txt")/$(there "$V/lock.d")/$(ls -d "$V"/lock.d.stale.* 2>/dev/null | wc -l | tr -d ' ')" = "DONE/new/no/0" ] && n=$((n + 1))
done; ck "lock: three runs racing for a dead holder's lock, every round ends applied and unlocked" "$n" 12
# a stale lock is taken where it stands: `taken` inside it lets one caller in
setup 1 2; mkdir -p "$V/lock.d/taken.$(cat /proc/sys/kernel/random/boot_id)"; echo "$other" >"$V/lock.d/pid"; run run
ck "lock: one being taken over by another caller is busy" "$(grep -c busy "$W/err")/$(cat "$M/a.txt")/$(cat "$V/lock.d/pid")" "1/old/$other"
touch -d "@$(( $(date +%s) - 600 ))" "$V/lock.d/taken.$(cat /proc/sys/kernel/random/boot_id)"; run run
ck "lock: a takeover cut short is finished by the next run" "$(state)/$(cat "$M/a.txt")/$(there "$V/lock.d")" DONE/new/no
setup 1 2; mkdir "$V/lock.d"; echo $$ >"$V/lock.d/pid"; echo earlier-boot >"$V/lock.d/boot"; run run
ck "lock: from an earlier boot, its pid now another process" "$(state)/$(there "$V/lock.d")" DONE/no
setup 1 2; mkdir "$V/lock.d"; run run; ck "lock: no pid yet, somebody is taking it" "$(grep -c busy "$W/err")/$(cat "$M/a.txt")" 1/old
touch -d "@$(( $(date +%s) - 600 ))" "$V/lock.d"; run run; ck "lock: no pid and old, taken" "$(state)/$(there "$V/lock.d")" DONE/no

# the boot log is appended to by the hook on every boot
setup 2 2; head -c 200000 /dev/zero | tr '\000' 'x' >"$V/boot.log"; echo last-line >>"$V/boot.log"
VDLU_DIR=$V MODULE_DIR=$M MODID=m $run_sh "$M/vdlu/update.sh" boot >>"$V/boot.log" 2>&1
sz=$(wc -c <"$V/boot.log"); ck "boot log: cut to its recent half, in place" "$([ "$sz" -le 40000 ] && echo small || echo "$sz")/$(grep -c last-line "$V/boot.log")/$(there "$V/boot.log.tmp")" small/1/no

echo "engine-flow-test: $pass passed, $fail failed"
[ "$fail" = 0 ]
