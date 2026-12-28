#!/usr/bin/env bash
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
# signature-test.sh: signs a manifest with a throwaway key and checks that engine/vdlu-verify accepts it as is and
# rejects EVERY altered form, the ones that keep it valid JSON for the engine's parser above all.
#
#   tools/signature-test.sh [path/to/vdlu-verify]     exit 0 = all pass, 1 = a case failed
#
# Needs openssl and a C compiler (ed25519-mini is built for the host).
set -u
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
W=$(mktemp -d) || exit 2; trap 'rm -rf "$W"' EXIT
mkdir -p "$W/keyring"; cp "${1:-$here/engine/vdlu-verify}" "$W/vdlu-verify"
src=$here/verify/ed25519-mini
${CC:-cc} -O2 -w -I"$src" -o "$W/ed25519-mini" "$src/main.c" "$src/tweetnacl.c" || { echo "cannot build ed25519-mini" >&2; exit 2; }
openssl genpkey -algorithm ed25519 -out "$W/k.pem" 2>/dev/null
openssl pkey -in "$W/k.pem" -pubout -outform DER | tail -c 32 >"$W/keyring/t.pub"
h=$(printf %064d 0)
printf '{"channel":"stable","delete":[],"files":[{"class":"live","enc":"raw","mode":"0644","path":"a","sha256":"%s","size":1}],"key_id":"","module":"m","schema":1,"sig":"","version":2}\n' "$h" >"$W/good"
sh "$here/producer/vdlu-sign" "$W/good" "$W/k.pem" t 2>/dev/null || { echo "vdlu-sign failed" >&2; exit 2; }
pass=0 fail=0
check() { # name want(0|1) file
	sh "$W/vdlu-verify" "$3" "$W/keyring" >/dev/null 2>&1; got=$?; [ "$got" = 0 ] || got=1
	if [ "$got" = "$2" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1"; fi
}
alter() { # name python-expression on t (the signed text)
	python3 -I - "$W/good" "$W/bad" "$2" <<'PY'
import sys
t = open(sys.argv[1]).read(); i = t.index('"sig":"') + 7; j = t.index('"', i)
open(sys.argv[2], 'w').write(eval(sys.argv[3], {'t': t, 'i': i, 'j': j}))
PY
	cmp -s "$W/good" "$W/bad" && { echo "FAIL $1: the alteration changed nothing"; fail=$((fail + 1)); return; }
	check "$1" 1 "$W/bad"
}
check "the signed manifest is accepted" 0 "$W/good"
alter "fields injected after the signature" "t[:j+1] + ' ,\"files\" :[ {\"path\" :\"x\"} ] ,\"zz\" :\"q' + t[j:]"
alter "a space after the signature" "t[:j+1] + ' ' + t[j+1:]"
alter "text inside the signature value" "t[:j] + ' ,' + t[j:]"
alter "a second sig field" "t[:j+2] + '\"sig\":\"AAAA\",' + t[j+2:]"
alter "a changed version" "t.replace('\"version\":2', '\"version\":3')"
alter "a changed path" "t.replace('\"path\":\"a\"', '\"path\":\"b\"')"
alter "a field appended at the end" "t.replace(':2}', ':2,\"files\" :[]}')"
alter "a NUL byte" "t.replace('\"version\"', '\\0\"version\"')"
# ...and for the reason it must be: a grep that calls the file binary would reject it by accident
sh "$W/vdlu-verify" "$W/bad" "$W/keyring" 2>&1 | grep -q 'NUL byte in manifest' && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL a NUL byte is refused by its own guard"; }
python3 -I - "$W/good" "$W" <<'PY'
import sys
t = open(sys.argv[1]).read(); i = t.index('"sig":"'); j = t.index('",', i) + 2
block, rest = t[i:j], t[:i] + t[j:]; n = 0
for k in range(len(rest)):
    if k != i:
        open('%s/move.%d' % (sys.argv[2], n), 'w').write(rest[:k] + block + rest[k:]); n += 1
PY
moved=0 took=0
for m in "$W"/move.*; do moved=$((moved + 1)); sh "$W/vdlu-verify" "$m" "$W/keyring" >/dev/null 2>&1 && took=$((took + 1)); done
if [ "$took" = 0 ] && [ "$moved" -gt 100 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL the sig field moved: $took of $moved positions accepted"; fi
alter "no signature" "t[:i] + t[j:]"
# a manifest of a size no module has yet: cutting it in the shell took minutes, and on Android it could not be hashed at all
python3 -I - "$W/large" <<'PY'
import sys, json, hashlib
f = [{"class": "live", "enc": "raw", "mode": "0644", "path": "d/f-%05d" % i, "sha256": hashlib.sha256(b"%d" % i).hexdigest(), "size": i} for i in range(2600)]
m = {"channel": "stable", "delete": [], "files": f, "key_id": "", "module": "m", "schema": 1, "sig": "", "version": 2, "version_name": "v2"}
open(sys.argv[1], "w").write(json.dumps(m, sort_keys=True, separators=(",", ":")) + "\n")
PY
timeout 20 sh "$here/producer/vdlu-sign" "$W/large" "$W/k.pem" t 2>/dev/null
timeout 20 sh "$W/vdlu-verify" "$W/large" "$W/keyring" >/dev/null 2>&1; got=$?
if [ "$got" = 0 ] && [ "$(wc -c <"$W/large")" -gt 262144 ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL a manifest over 256 KiB is verified in time: rc=$got"; fi
sed 's|"path":"d/f-00007"|"path":"d/f-00008"|' "$W/large" >"$W/large.bad"; timeout 20 sh "$W/vdlu-verify" "$W/large.bad" "$W/keyring" >/dev/null 2>&1 && { fail=$((fail + 1)); echo "FAIL a large manifest with one path changed was accepted"; } || pass=$((pass + 1))
# Each structural guard, by the reason it gives. A wrong signature would turn all of these away as well, so a guard
# that stopped working would hide behind it: the message says which one answered.
says() { # name python-expression expected-message
	python3 -I - "$W/good" "$W/bad" "$2" <<'PY'
import sys
t = open(sys.argv[1]).read(); i = t.index('"sig":"') + 7; j = t.index('"', i)
open(sys.argv[2], 'w').write(eval(sys.argv[3], {'t': t, 'i': i, 'j': j}))
PY
	if sh "$W/vdlu-verify" "$W/bad" "$W/keyring" 2>&1 | grep -qF "$3"; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL $1: not refused with \"$3\""; fi
}
says "guard: the field is not right after schema" "t.replace('\"schema\":1,', '\"schema\":2,')" "sig field out of place"
says "guard: something after the version" "t.replace(':2}', ':2,\"zz\":1}')" "sig field out of place"
says "guard: a quote inside the version name" "t.replace(':2}', ':2,\"version_name\":\"a\\\\\"b\"}')" "sig field out of place"
says "guard: the field too far from the end" "t.replace(':2}', ':2,\"version_name\":\"' + 'v' * 5000 + '\"}')" "sig field out of place"
says "guard: a character that is not base64 in the value" "t[:i] + 'ab cd' + t[j:]" "malformed sig value"
says "guard: a second sig field" "t[:j+2] + '\"sig\":\"AAAA\",' + t[j+2:]" "more than one sig field"
says "guard: no sig field" "t.replace('\"sig\":\"', '\"sgi\":\"')" "manifest has no sig field"

# Module scripts run under busybox at boot, whose grep has no -b and whose tools are fewer than the PC's. With such a
# grep first in PATH the signer and the verifier must still agree.
mkdir "$W/slim"; realgrep=$(command -v grep)
printf '#!/bin/sh\nfor a in "$@"; do case "$a" in --) break ;; -*b*) echo "grep: invalid option -- b" >&2; exit 2 ;; -*) ;; *) break ;; esac; done\nexec "%s" "$@"\n' "$realgrep" >"$W/slim/grep"; chmod 755 "$W/slim/grep"
(PATH="$W/slim:$PATH"; export PATH; echo x | grep -bo x >/dev/null 2>&1) && { fail=$((fail + 1)); echo "FAIL the slim grep still takes -b"; }
cp "$W/good" "$W/slimsigned"; sed -i 's/"sig":"[^"]*"/"sig":""/' "$W/slimsigned"
(PATH="$W/slim:$PATH"; export PATH; sh "$here/producer/vdlu-sign" "$W/slimsigned" "$W/k.pem" t >/dev/null 2>&1 && sh "$W/vdlu-verify" "$W/slimsigned" "$W/keyring" >/dev/null 2>&1) && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL signing and verifying with a grep that has no -b"; }
(PATH="$W/slim:$PATH"; export PATH; sh "$W/vdlu-verify" "$W/large.bad" "$W/keyring" >/dev/null 2>&1) && { fail=$((fail + 1)); echo "FAIL the slim grep accepted a changed manifest"; } || pass=$((pass + 1))
cmp -s "$W/good" "$W/slimsigned" && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL the slim grep signs differently"; }
# a version label long enough to push the field out of the verifier's window is refused when signing, not on the device
python3 -I - "$W/good" "$W/longname" <<'PY'
import sys
t = open(sys.argv[1]).read().rstrip("\n"); i = t.index('"sig":"') + 7; j = t.index('"', i)
open(sys.argv[2], "w").write(t[:i] + t[j:-1] + ',"version_name":"' + "v" * 4000 + '"}\n')
PY
sh "$here/producer/vdlu-sign" "$W/longname" "$W/k.pem" t >/dev/null 2>&1; got=$?
if [ "$got" != 0 ] && grep -q '"sig":""' "$W/longname"; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL a manifest the device would refuse was signed: rc=$got"; fi
# the files under test, seen while they are checked, with the umask 0 of a root manager
mv "$W/ed25519-mini" "$W/mini.real"
printf '#!/bin/sh\n{ stat -c %%a "${2%%/*}" "$2" "$3"; dirname "$2"; } >"%s/seen"\nexec "%s/mini.real" "$@"\n' "$W" "$W" >"$W/ed25519-mini"; chmod 755 "$W/ed25519-mini"
(umask 0; sh "$W/vdlu-verify" "$W/good" "$W/keyring" >/dev/null 2>&1); got=$?
if [ "$got" = 0 ] && [ "$(head -3 "$W/seen" | tr '\n' ' ')" = "700 600 600 " ] && [ "$(dirname "$(tail -1 "$W/seen")")" = "$W" ]; then pass=$((pass + 1))
else fail=$((fail + 1)); echo "FAIL private temporary files: rc=$got $(tr '\n' ' ' <"$W/seen")"; fi
[ -z "$(ls -d "$W"/vdlu-verify.?????? 2>/dev/null)" ] && pass=$((pass + 1)) || { fail=$((fail + 1)); echo "FAIL temporary dir left behind"; }
echo "signature-test: $pass passed, $fail failed"
[ "$fail" = 0 ]
