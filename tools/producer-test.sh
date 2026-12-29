#!/bin/sh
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
# producer-test.sh: the release-side tools on a throwaway feed. vdlu-gc must never remove a blob a retained
# release needs, and must refuse to prune whenever it cannot read a manifest it has to protect.
#
#   tools/producer-test.sh [path/to/vdlu-gc]     exit 0 = all pass, 1 = a case failed
set -u
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
gc=${1:-$here/producer/vdlu-gc}; pack=$here/producer/vdlu-pack
W=$(mktemp -d) || exit 2; trap 'rm -rf "$W"' EXIT
pass=0 fail=0
ck() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1: got [$2] want [$3]"; fi; }
blobs() { ls "$F/blobs" | wc -l | tr -d ' '; }
release() { # version content: one file that changes every release, one that never does
	mkdir -p "$W/tree"; printf 'id=m\nversion=v%s\n' "$1" >"$W/tree/module.prop"; echo "$2" >"$W/tree/a.txt"; echo same >"$W/tree/b.txt"
	python3 "$pack" "$W/tree" "$F" m "$1" 2>/dev/null
}
feed() { F=$W/feed; rm -rf "$F" "$W/tree"; }
gcrun() { python3 "$gc" "$F" "$@" >"$W/out" 2>"$W/err"; }

feed; release 1 one; gcrun --apply; release 2 two; gcrun --apply
ck "a release with nothing to prune is still archived" "$(ls "$F/manifests" | tr '\n' ' ')" "1.json 2.json "
ck "the release before the current one keeps its blobs" "$(blobs)" 5
for v in 3 4 5 6; do release $v "v$v"; gcrun --apply; done
ck "only the retention window is kept" "$(blobs)" 9
feed; release 1 one; release 2 two; gcrun
ck "dry run by default: nothing removed" "$(blobs)/$(grep -c WOULD-REMOVE "$W/out")" 5/2
feed; release 1 one; gcrun --apply; release 2 two; echo '{"files":' >"$F/manifest.json"; gcrun --apply; rc=$?
ck "current manifest unreadable: refuses, removes nothing" "$rc/$(blobs)" 2/5
feed; release 1 one; gcrun --apply; release 2 two; rm "$F/manifest.json"; gcrun --apply; rc=$?
ck "current manifest absent: refuses, removes nothing" "$rc/$(blobs)" 2/5
feed; release 1 one; gcrun --apply; release 2 two; echo junk >"$F/manifests/1.json"; gcrun --apply; rc=$?
ck "an archived manifest unreadable: refuses" "$rc/$(blobs)" 2/5
feed; release 1 one; release 2 two; gcrun --apply --keep "$W/absent.json"; rc=$?
ck "a --keep file that cannot be read: refuses" "$rc/$(blobs)" 2/5
feed; release 1 one; cp "$F/manifest.json" "$W/keep.json"; release 2 two; gcrun --apply --keep "$W/keep.json"
ck "a --keep manifest protects its blobs" "$(blobs)" 5
feed; release 1 one; python3 "$pack" "$W/tree" "$F" m 2 --version-name 'v2 "x"' 2>/dev/null; rc=$?
ck "vdlu-pack refuses a version name the verifier would reject" "$rc/$(grep -c '"version":1' "$F/manifest.json")" 2/1
feed; release 1 one; gcrun --apply; release 1 again; gcrun --apply; release 2 two; gcrun --apply; gcrun
ck "the same version packed again: what was published last keeps its blobs" "$(grep -o '"sha256":"[0-9a-f]*"' "$F/manifests/1.json" | cut -d'"' -f4 | while read -r h; do [ -f "$F/blobs/$h" ] || echo "$h"; done | wc -l | tr -d ' ')" 0

# ---- vdlu-pack: the whole manifest of a small tree, field by field
T=$W/tree; feed; mkdir -p "$T/system/bin" "$T/zygisk" "$T/vdlu/keyring" "$T/META-INF" "$T/bin"; printf 'id=m\nversion=v1\n' >"$T/module.prop"
echo a >"$T/system/bin/x"; echo b >"$T/zygisk/arm64-v8a.so"; echo c >"$T/service.sh"; echo d >"$T/my rule's \$file"; : >"$T/empty"; echo r >"$T/sepolicy.rule"
for f in vdlu/baseline.json vdlu/keyring/k.pub vdlu/omit META-INF/u customize.sh update.json a.sha256 RELEASE.md; do echo no >"$T/$f"; done
seq 1 3000 >"$T/bin/big"; chmod 775 "$T/bin/big"; chmod 664 "$T/module.prop"; ln -s x "$T/system/bin/link"
SOURCE_DATE_EPOCH=0 python3 "$pack" "$T" "$F" m 1 2>"$W/err"; cp "$F/manifest.json" "$W/one.json"
ck "manifest: order, class, mode, encoding, size, and nothing that belongs to the .zip" "$(python3 -c '
import json,sys
m=json.load(open(sys.argv[1])); print(m["module"],m["version"],m["version_name"],m["built"],m["engine_min"],m["channel"],m["delete"],repr(m["sig"]))
for f in m["files"]: print(f["path"],f["class"],f["mode"],f["enc"],f["size"])' "$F/manifest.json")" "m 1 v1 1970-01-01T00:00:00Z 3 stable [] ''
bin/big live 0755 gz 13893
empty live 0644 raw 0
module.prop live 0644 raw 16
my rule's \$file live 0644 raw 2
sepolicy.rule reboot 0644 raw 2
service.sh soft 0644 raw 2
system/bin/x reboot 0644 raw 2
zygisk/arm64-v8a.so reboot 0644 raw 2"
ck "every blob is there under its hash" "$(python3 -c '
import json,sys,gzip,hashlib
n=0
for f in json.load(open(sys.argv[1]+"/manifest.json"))["files"]:
    b=open(sys.argv[1]+"/blobs/"+f["sha256"]+(".gz" if f["enc"]=="gz" else ""),"rb").read(); b=gzip.decompress(b) if f["enc"]=="gz" else b
    n+=hashlib.sha256(b).hexdigest()!=f["sha256"]
print(n)' "$F")" 0
h=$(python3 -c 'import json,sys; print([f["sha256"] for f in json.load(open(sys.argv[1]))["files"] if f["path"]=="service.sh"][0])' "$F/manifest.json"); echo damaged >"$F/blobs/$h"
SOURCE_DATE_EPOCH=0 python3 "$pack" "$T" "$F" m 1 2>/dev/null; ck "packed again: same manifest, a damaged blob is written again" "$(cmp -s "$F/manifest.json" "$W/one.json" && echo same)/$(cat "$F/blobs/$h")" same/c
mkdir "$W/x"; printf '#!/system/bin/sh\n' >"$W/x/a.sh"; printf '\177ELFx' >"$W/x/b"; echo t >"$W/x/c.txt"; printf '#!/bin/sh\n' >"$W/x/d.sh"
chmod 644 "$W"/x/*; chmod 700 "$W/x/d.sh"; python3 "$pack" "$W/x" "$W/xo" x 1 --version-name 1.0 >/dev/null 2>&1
ck "scripts and programs are executable whatever the mode on disk, the rest is left alone" "$(python3 -c 'import json,sys; print(*(f["path"]+f["mode"] for f in json.load(open(sys.argv[1]))["files"]))' "$W/xo/manifest.json")" "a.sh0755 b0755 c.txt0644 d.sh0711"
rm "$T/empty" "$T/vdlu/omit"; python3 "$pack" "$T" "$F" m 2 --version-name 2.0 --prev "$W/one.json" 2>/dev/null; ck "delete[]: the file that left, never what is only of the .zip" "$(grep -o '"delete":\[[^]]*\]' "$F/manifest.json")" '"delete":["empty"]'
mkdir "$T/empty"; echo z >"$T/empty/z"; python3 "$pack" "$T" "$F" m 2 --version-name 2.0 --prev "$W/one.json" 2>/dev/null; ck "a file that became a folder is refused" $? 2
rm -r "$T/empty" "$T/bin"; echo z >"$T/bin"; python3 "$pack" "$T" "$F" m 2 --version-name 2.0 --prev "$W/one.json" 2>/dev/null; ck "a folder that became a file is refused" $? 2
rm "$T/bin"; ln -s x "$T/empty"; python3 "$pack" "$T" "$F" m 2 --version-name 2.0 --prev "$W/one.json" 2>/dev/null; ck "a file that became a link is refused" $? 2
rm "$T/empty"; truncate -s 134217729 "$T/huge"; python3 "$pack" "$T" "$F" m 2 --version-name 2.0 2>/dev/null; ck "a file no device accepts is refused" $? 2; rm "$T/huge"
mkdir "$W/k"; echo only >"$W/k/x.pub"; sh "$here/producer/vdlu-keygen" x "$W/k" 2>/dev/null; ck "vdlu-keygen never writes over a public key" "$?/$(cat "$W/k/x.pub")/$(ls "$W/k" | wc -l | tr -d ' ')" 1/only/1
echo "producer-test: $pass passed, $fail failed"
[ "$fail" = 0 ]
