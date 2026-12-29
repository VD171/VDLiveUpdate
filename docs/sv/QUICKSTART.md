<!--
  ======================================================================
   VDLiveUpdate (VDLU)  ::  flashless, incremental module updates
   A self-update engine for KernelSU/APatch/Magisk modules: fetch only the
   files that changed, apply the live ones with no reboot, verified by ed25519.

   Copyright (C) 2026  VD171
   SPDX-License-Identifier: Apache-2.0

   Licensed under the Apache License, Version 2.0; you may obtain a copy at
   http://www.apache.org/licenses/LICENSE-2.0

   Site           : https://vd171.ru
   Site           : https://vd.priv8.ru
   Site           : https://vd171.github.io/VD-Modules/
   Source         : https://github.com/VD171/VDLiveUpdate
   GitHub         : @VD171 https://github.com/VD171
   XDA-Developers : @VD171 https://xdaforums.com/m/vd171.4699873/
   Telegram       : @VD_Priv8 https://t.me/VD_Priv8
   Channel        : @Priv8_VD https://t.me/Priv8_VD
   Discord        : @VD.Priv8 https://discord.com/users/1296831918989639721
   E-mail         : vd.priv8@pm.me
  ======================================================================
-->

> **Languages:** [English](../QUICKSTART.md) · [العربية](../ar/QUICKSTART.md) · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · [Español](../es/QUICKSTART.md) · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · [Bahasa Indonesia](../id/QUICKSTART.md) · [Italiano](../it/QUICKSTART.md) · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · [Português](../pt/QUICKSTART.md) · [Русский](../ru/QUICKSTART.md) · Svenska · [ไทย](../th/QUICKSTART.md) · [Türkçe](../tr/QUICKSTART.md) · [Українська](../uk/QUICKSTART.md) · [Tiếng Việt](../vi/QUICKSTART.md) · [中文](../zh/QUICKSTART.md)

---

# VDLU-adoptions-quickstart

En kopiera-klistra-checklista för att vendora **VDLiveUpdate** in i en modul. VDLU är inte en
modul i sig: den släpps in i `<module>/vdlu/` och levereras inuti din moduls zip. För den
fullständiga motiveringen se [`INTERFACES.md`](INTERFACES.md) (sömkontraktet),
[`ENGINE.md`](ENGINE.md), [`PRODUCER.md`](PRODUCER.md) och [`WEBUI.md`](WEBUI.md).

Ersätt `<id>` med din signeringsnyckels id, `<abi>` med enhets-ABI:erna du levererar
(`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), och `<module>` med ditt modulträd.

## Mål-layout

Detta är det exakta `vdlu/`-trädet som modulen bär efter adoption:

```
<module>/
├── module.prop
├── post-fs-data.sh            # pre-zygote trigger: sh "$MODDIR/vdlu/update.sh" boot
├── webroot/
│   └── index.html             # your WebUI, wiring the Updates panel (step 5)
└── vdlu/
    ├── update.sh              # the engine (vendored byte-for-byte)
    ├── vdlu-verify            # ed25519 verify shim (device-side, no openssl)
    ├── verify/
    │   └── <abi>/ed25519-mini # per-ABI verifier binary
    ├── keyring/
    │   └── <id>.pub           # RAW 32-byte public key (NEVER the PEM)
    ├── config.default         # profile + source + automation defaults
    └── baseline.json          # install seed (unsigned, keyless)
```

Engines muteringsbara tillstånd (`config`, `current.json`, journal, lock) bor i
Tier-2, `/data/adb/<modid>/vdlu/`, utanför modul-dir:en, `config.default` seedar det vid första
körningen.

## 1. Vendora engine

Kopiera engine, verify-shimmen och per-ABI-verifieraren till `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

Leverera endast de ABI:er du stödjer, `customize.sh` kan beskära `verify/` till enhetens ABI
vid installationstid.

## 2. Generera en signeringsnyckel (engångs)

```sh
producer/vdlu-keygen <id> ./keys
```

Detta avger `<id>.pem` (privat, håll den borta från varje enhet och från varje repo-push),
`<id>.pub` (PEM, endast PC-sidig) och `<id>.pub.raw` (RAW 32 byte, för enhetens keyring).

## 3. Bädda in den råa publika nyckeln

Enhetens keyring håller den **RAW 32-byte** nyckeln, aldrig PEM (`ed25519-mini`
kan inte läsa en PEM):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

Keyringen är stabil över releaser (den ändras bara vid nyckelrotation): vid en
om-vendoring, **verifiera, skriv inte över**.

## 4. Skriv config

Leverera `config.default` i `<module>/vdlu/` (seedar Tier-2-`config` vid första körningen):

```
auto_on_reboot=1
auto_on_webui_open=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
# public feed: signature mandatory, downgrade blocked
profile=hardened
net_policy=any
pubkey_dir=keyring
# apply_busy_file=/data/adb/<modid>/.busy   # OPT-IN: defer APPLY while this path exists (e.g. a running backup)
```

Använd `profile=trusted` endast för en privat `file://`/SSH-källa (verify best-effort, varje
blobs sha256 kontrolleras fortfarande). Varje värde annat än det bokstavliga `trusted` behandlas
som `hardened` (fail-closed).

## 5. Koppla triggrarna

**Vid reboot** (`auto_on_reboot`): anropa engine pre-zygote från `post-fs-data.sh` så att
förberedda filer (en `.so`, ett `/system`-overlay, en `sepolicy.rule`) byts in utan en extra
reboot:

```sh
# <module>/post-fs-data.sh
MODDIR=${0%/*}
export MODID=<module> MODULE_DIR="$MODDIR" VDLU_DIR=/data/adb/<module>/vdlu
[ -s "$VDLU_DIR/config" ] || { mkdir -p "$VDLU_DIR" && cp "$MODDIR/vdlu/config.default" "$VDLU_DIR/config"; } 2>/dev/null
# auto_on_reboot=0 means "do not look for updates at boot". Files already staged by an update the user asked for are
# always swapped in, or they would wait forever. A failed update waits for the user.
pending=0
grep '"reboot_pending":true' "$VDLU_DIR/journal.json" 2>/dev/null | grep -qv '"state":"ERROR"' && pending=1
if [ "$pending" = 1 ] || grep -q '^auto_on_reboot=1' "$VDLU_DIR/config" 2>/dev/null; then
	sh "$MODDIR/vdlu/update.sh" boot &
	engine=$!
	# Staged files must land before zygote and need no network: wait for them, but never more than 6 s, because every
	# module shares the time the manager allows here. Any other boot may wait for the network, so it is not waited for.
	n=0
	while [ "$pending" = 1 ] && kill -0 "$engine" 2>/dev/null && [ "$n" -lt 60 ]; do sleep 0.1; n=$((n + 1)); done
fi
```

**Vid WebUI-öppning** (`auto_on_webui_open`): koppla in den färdiga Updates-panelen i din
`webroot/index.html`:

```html
<link rel="stylesheet" href="vdlu.css">
<script src="vdlu.js"></script>
<script>
  VDLU.init({
    moduleDir: '/data/adb/modules/' + MODID,
    vdluDir:   '/data/adb/' + MODID + '/vdlu',
    modid:     MODID,
    module:    'YourModule'
  });
  VDLU.onWebUIOpen();                                             // evaluates journal + banner + auto_on_webui_open
  VDLU.mountUpdatesPanel(document.getElementById('b-updates'));  // the "Updates" tab
</script>
```

(`vdlu.js` / `vdlu.css` vendoras från `webui/`, en översättning kan läggas till med
`i18n: window.VDLU_I18N_<LANG>`.)

## 6. Signera flödet i ditt release-workflow

Vid varje release, packa det slutliga modulträdet och signera manifestet. Håll den privata
nyckeln på operatormaskinen, aldrig i CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

## 7. Leverera baseline

Generera `baseline.json` över det levererade trädet och placera det vid
`<module>/vdlu/baseline.json`. Det seedar `current.json` vid en ny installation så att enheten
föds "aktuell" (ingen om-hämtning). Det är en **lokal betrodd seed**: osignerad och nyckellös,
så CI kan bygga det utan att någonsin röra signeringsnyckeln:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Det är icke-fatalt om det saknas (enheten börjar bara från `0` vid den första uppdateringen).

Om du också publicerar en avskalad (lite) eller ABI-specifik `.zip`, lägg till `vdlu/omit` i den med de sökvägar den utelämnar, en per rad, så att en uppdatering via flödet håller den lite. Se [`INTERFACES.md`](INTERFACES.md) avsnitt 3.

## 8. Städa vid avinstallation

Tillståndskatalogen ligger utanför modulen, så hanteraren tar inte bort den tillsammans med modulen. Utan städning blir rollback-kopiorna, nedladdningscachen och journalen kvar på enheten, och en senare installation skulle ta den journalen för sin egen. Lägg till detta i `uninstall.sh`:

```sh
VDLU_DIR=/data/adb/<module>/vdlu
case "${VDLU_DIR:-}" in
  /data/adb/?*/vdlu)
    if [ -d "$VDLU_DIR" ] && [ ! -L "$VDLU_DIR" ]; then
      for _v in "$VDLU_DIR"/* "$VDLU_DIR"/.[!.]* "$VDLU_DIR"/..?*; do
        [ -e "$_v" ] || [ -L "$_v" ] || continue
        [ "${_v##*/}" = config ] || rm -rf "$_v"
      done
    fi ;;
esac
```

`config` innehåller användarens val och är därför det enda som blir kvar.

---

Det är hela adoptionen. `sh -n <module>/vdlu/update.sh` måste passera, testa producern
och engine från början till slut så som visas i [`PRODUCER.md`](PRODUCER.md) och root-README
innan du levererar.

<!-- doc-footer -->

---

> _Denna dokumentation genererades med Claude (Anthropic) och underhålls av VD171. Rättelser och förbättringar välkomnas, se [CONTRIBUTING.md](CONTRIBUTING.md)._
