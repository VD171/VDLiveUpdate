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

# Quick Start

Dit is de adoptie-checklist: hoe je **VDLiveUpdate (VDLU)** in een
KernelSU- / APatch- / Magisk-module vendort. VDLU is zelf geen module. Het wordt gedropt in
`<module>/vdlu/` en levert mee binnen de zip van je module, zodat een geinstalleerde module zich
flashloos kan bijwerken van een gesigneerde feed die je publiceert.

Vervang overal `<id>` door je signeringssleutel-id, `<abi>` door de ABI(('s)
van het apparaat die je meelevert (`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), en `<module>`
door je moduleboom.

Voor de rationale achter elk onderdeel, zie [[Engine]], [[Producer]], [[WebUI]] en
[[Security and Trust Model]].

## De in-module `vdlu/`-indeling

Dit is de exacte boom die je module draagt na adoptie:

```
<module>/
|-- module.prop
|-- post-fs-data.sh            # pre-zygote trigger: sh "$MODDIR/vdlu/update.sh" boot
|-- webroot/
|   `-- index.html             # your WebUI, wiring the Updates panel (step 5)
`-- vdlu/
    |-- update.sh              # the engine (vendored byte-for-byte)
    |-- vdlu-verify            # ed25519 verify shim (device-side, no openssl)
    |-- verify/
    |   `-- <abi>/ed25519-mini # per-ABI verifier binary
    |-- keyring/
    |   `-- <id>.pub           # RAW 32-byte public key (NEVER the PEM)
    |-- config.default         # profile + source + automation defaults
    `-- baseline.json          # install seed (unsigned, keyless)
```

De muteerbare toestand van de engine (`config`, `current.json`, journal, lock, blob-cache)
leeft in Tier-2 op `/data/adb/<modid>/vdlu/`, buiten de moduledirectory.
`config.default` seedt die Tier-2-`config` bij de eerste run. Zie [[Engine]] voor de
volledige toestandsindeling.

## 1. Vendor de engine

Kopieer de engine, de verify-shim en het per-ABI-verifier-binary in
`<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh   <module>/vdlu/update.sh
cp engine/vdlu-verify <module>/vdlu/vdlu-verify
cp -r verify/<abi>    <module>/vdlu/verify/<abi>    # ed25519-mini per ABI
```

Lever alleen de ABI's mee die je ondersteunt. Je `customize.sh` kan `verify/` terugsnoeien tot
de ABI van het apparaat op install-tijd.

## 2. Genereer een signeringssleutel (eenmalig)

```sh
producer/vdlu-keygen <id> ./keys
```

Dit zendt drie bestanden uit:

- `<id>.pem`: de private sleutel. Houd hem van elk apparaat en buiten elke repo-push
  of CI-secret.
- `<id>.pub`: de PEM publieke sleutel. Alleen pc-zijdig (gebruikt door `vdlu-sign`).
- `<id>.pub.raw`: de RAUWE publieke sleutel van 32 bytes, voor de keyring van het apparaat.

Zie [[Security and Trust Model]] voor waarom de splitsing ertoe doet.

## 3. Bed de rauwe publieke sleutel in

De keyring van het apparaat houdt de **RAUWE 32-byte**-sleutel, nooit de PEM. `ed25519-mini`
kan geen PEM lezen, dus de PEM hierheen kopiëren breekt verificatie op het apparaat:

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

De keyring is stabiel over releases heen: die verandert alleen bij sleutelrotatie. Bij een
opnieuw vendoren, **verifieer hem, overschrijf hem niet**.

## 4. Schrijf de config

Lever `config.default` mee in `<module>/vdlu/`. Het seedt de Tier-2-`config` bij de eerste
run:

```
auto_on_reboot=1
auto_on_webui_open=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
profile=hardened        # public feed: signature mandatory, downgrade blocked
net_policy=any
pubkey_dir=keyring
```

Gebruik `profile=trusted` alleen voor een private `file://`- of SSH-bron (verify is
daar best-effort, maar de sha256 van elke blob wordt nog steeds gecontroleerd). Elke andere waarde
dan het letterlijke `trusted` wordt als `hardened` behandeld, fail-closed. Zie
[[Security and Trust Model]] voor de volledige profielsemantiek.

## 5. Bedraad de triggers

**Bij herstart** (`auto_on_reboot`): roep de engine pre-zygote aan vanuit
`post-fs-data.sh`, zodat gefaseerde bestanden van de herstartklasse (een `.so`, een `/system`-overlay,
een `sepolicy.rule`) inwisselen zonder extra herstart:

```sh
# <module>/post-fs-data.sh
MODDIR=${0%/*}
export MODID=<module> MODULE_DIR="$MODDIR" VDLU_DIR=/data/adb/<module>/vdlu
[ -f "$VDLU_DIR/config" ] || { mkdir -p "$VDLU_DIR" && cp "$MODDIR/vdlu/config.default" "$VDLU_DIR/config"; } 2>/dev/null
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

**Bij WebUI-open** (`auto_on_webui_open`): bedraad het drop-in Updates-paneel in je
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
  VDLU.onWebUIOpen();                                            // journal + banner + auto_on_webui_open
  VDLU.mountUpdatesPanel(document.getElementById('b-updates'));  // the "Updates" tab
</script>
```

`vdlu.js` en `vdlu.css` worden gevendord vanuit `webui/`. Een vertaling kan worden toegevoegd
met `i18n: window.VDLU_I18N_<LANG>`. Zie [[WebUI]] voor het paneelcontract.

## 6. Signeer de feed in je release-workflow

Pack bij elke release de definitieve moduleboom en signeer het manifest. Houd de private
sleutel op de operator-machine, nooit in CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> \
                    --version-name v<versionCode> --channel stable \
                    [--prev ./prev/manifest.json]      # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

`vdlu-pack` is inhoudsgeadresseerd en dedupliceert, zodat publiceren incrementeel is:
ongewijzigde blobs worden nooit herpusht. Zie [[Producer]] en [[Feed Format]].

## 7. Lever de baseline mee

Genereer `baseline.json` over de meegeleverde boom en plaats die op
`<module>/vdlu/baseline.json`. Het seedt `current.json` bij een verse installatie, zodat het
apparaat "current" wordt geboren en zijn eigen meegeleverde versie niet herdownloadt. Het is een
**lokale vertrouwde seed**: ongesigneerd en keyless, zodat CI het kan bouwen zonder ooit
de signeringssleutel aan te raken:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode> --version-name v<versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Het is niet-fataal indien afwezig: het apparaat start simpelweg vanaf versie `0` bij de
eerste update.

## 8. Ruim op bij het verwijderen

De statusmap staat buiten de module, dus de manager verwijdert die niet samen met de module. Zonder opruiming blijven de rollback-kopieën, de downloadcache en het journal op het apparaat staan, en een latere installatie zou dat journal voor het zijne aanzien. Voeg dit toe aan `uninstall.sh`:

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

`config` bevat de keuzes van de gebruiker en is daarom het enige dat blijft.

---

Dat is de hele adoptie. Voordat je meelevert, moet `sh -n <module>/vdlu/update.sh`
slagen, en zou je de producer en engine end-to-end moeten testen zoals getoond in
[[Contributing]] en [[Producer]].
