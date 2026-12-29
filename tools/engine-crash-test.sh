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
# engine-crash-test.sh: kills engine/update.sh at random moments, cuts or empties random state files as a power loss
# does, then lets it run again and requires a complete update every time. engine-flow-test.sh has the named cases.
#
#   tools/engine-crash-test.sh [seconds] [seed] [path/to/update.sh]     exit 0 = every round ended whole
#   KILL_WITHIN=250 tools/engine-crash-test.sh 60    kill within 2.5 s instead of 0.4: about the time one update takes on a phone
#
# A failure prints its seed. The moment of the kill depends on the machine, so a seed narrows a failure, it may not repeat it.
set -u
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
secs=${1:-45}; seed=${2:-$$}; engine=${3:-$here/engine/update.sh}; run_sh=sh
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

two_files() { # adds a live module.prop and a reboot-class z.so to the feed (no python: this also runs on a device)
	printf 'id=m\nversionCode=2\n' >"$W/f1"; echo 'new so' >"$W/f2"; add=''
	for t in "$W/f1 module.prop live" "$W/f2 z.so reboot"; do
		set -- $t; h=$(sha256sum "$1" | cut -d' ' -f1); cp "$1" "$F/blobs/$h"
		add="$add,{\"class\":\"$3\",\"enc\":\"raw\",\"mode\":\"0644\",\"path\":\"$2\",\"sha256\":\"$h\",\"size\":$(wc -c <"$1" | tr -d ' ')}"
	done
	sed "s|}],\"key_id\"|}$add],\"key_id\"|" "$F/manifest.json" >"$F/m" && mv -f "$F/m" "$F/manifest.json"
}
n=0; bad=0; seed=$((seed % 65536 + 1))
next() { seed=$((seed * 75 % 65537)); }    # small numbers: the shell of a phone counts in 32 bits
end=$(( $(date +%s) + secs ))
while [ "$(date +%s)" -lt $end ]; do n=$((n+1)); s0=$seed
	setup 1 2; echo old >"$M/z.so"; two_files; log=''
	for step in 1 2; do
		next; d=$(( seed % ${KILL_WITHIN:-40} )); c=run; [ $((seed / 7 % 2)) = 0 ] && c=boot
		VDLU_DIR=$V MODULE_DIR=$M MODID=m setsid sh "$M/vdlu/update.sh" $c >/dev/null 2>&1 & k=$!; sleep $((d / 100)).$(printf %02d $((d % 100))); kill -9 -- -$k 2>/dev/null; wait $k 2>/dev/null
		# power loss: one or two state files lose their end, or everything
		for x in 1 2; do next; r=$(( seed % 9 )); f=$(echo "target.json target.bak plan.tsv plan.del plan.count journal.json plan.settled none none" | cut -d' ' -f$((r+1)))
			if [ -f "$V/$f" ]; then z=$(wc -c <"$V/$f"); next; q=$(( seed % (z + 1) )); [ $((seed / 7 % 2)) = 0 ] && q=0; head -c $q "$V/$f" >"$W/h"; cp "$W/h" "$V/$f"; log="$log $c@$d:$f=$q/$z"; fi; done
		[ -d "$V/lock.d" ] && echo other-boot >"$V/lock.d/boot"
		for x in "$V"/lock.d/taken.*; do [ -d "$x" ] && mv "$x" "$V/lock.d/taken.other-boot"; done
	done
	run run; run boot; run run; run boot
	r="$(cat "$M/a.txt")/$(cat "$M/z.so")/$(grep -c versionCode=2 "$M/module.prop")"
	[ "$r" = "new/new so/1" ] || { bad=$((bad+1)); [ $bad -le 3 ] && echo "BAD seed=$s0 $r st=$(state) $log | $(tail -1 "$W/err")"; }
done
echo "engine-crash-test: $n rounds, $bad broken"
[ "$bad" = 0 ]
