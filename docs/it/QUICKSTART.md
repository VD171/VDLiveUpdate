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

> **Languages:** [English](../QUICKSTART.md) · [العربية](../ar/QUICKSTART.md) · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · [Español](../es/QUICKSTART.md) · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · [Bahasa Indonesia](../id/QUICKSTART.md) · Italiano · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · [Português](../pt/QUICKSTART.md) · [Русский](../ru/QUICKSTART.md) · [Svenska](../sv/QUICKSTART.md) · [ไทย](../th/QUICKSTART.md) · [Türkçe](../tr/QUICKSTART.md) · [Українська](../uk/QUICKSTART.md) · [Tiếng Việt](../vi/QUICKSTART.md) · [中文](../zh/QUICKSTART.md)

---

# Quickstart di adozione VDLU

Una checklist copia-incolla per vendorizzare **VDLiveUpdate** in un modulo. VDLU non è un
modulo esso stesso: viene inserito in `<module>/vdlu/` e spedito dentro lo zip del tuo
modulo. Per il rationale completo vedi [`INTERFACES.md`](INTERFACES.md) (il contratto di
costura), [`ENGINE.md`](ENGINE.md), [`PRODUCER.md`](PRODUCER.md) e [`WEBUI.md`](WEBUI.md).

Sostituisci `<id>` con l'id della tua chiave di firma, `<abi>` con l'/le ABI del
dispositivo che spedisci (`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), e `<module>` con
l'albero del tuo modulo.

## Layout di destinazione

Questo è l'esatto albero `vdlu/` che il modulo porta dopo l'adozione:

```
<module>/
├── module.prop
├── post-fs-data.sh            # trigger pre-zygote: sh "$MODDIR/vdlu/update.sh" boot
├── webroot/
│   └── index.html             # la tua WebUI, che collega il pannello Updates (passo 5)
└── vdlu/
    ├── update.sh              # l'engine (vendorizzato byte per byte)
    ├── vdlu-verify            # shim di verifica ed25519 (device-side, niente openssl)
    ├── verify/
    │   └── <abi>/ed25519-mini # binario verificatore per-ABI
    ├── keyring/
    │   └── <id>.pub           # chiave pubblica RAW da 32 byte (MAI il PEM)
    ├── config.default         # profile + source + default di automazione
    └── baseline.json          # seme di installazione (non firmato, senza chiave)
```

Lo stato mutabile dell'engine (`config`, `current.json`, journal, lock) risiede in
Tier-2, `/data/adb/<modid>/vdlu/`, fuori dalla directory del modulo, `config.default` lo
semina alla prima esecuzione.

## 1. Vendorizza l'engine

Copia l'engine, lo shim di verifica e il verificatore per-ABI in `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

Spedisci solo le ABI che supporti, `customize.sh` può potare `verify/` all'ABI del
dispositivo al momento dell'installazione.

## 2. Genera una chiave di firma (una tantum)

```sh
producer/vdlu-keygen <id> ./keys
```

Questo emette `<id>.pem` (privata, tienila fuori da ogni dispositivo e da ogni push su
repo), `<id>.pub` (PEM, solo PC-side) e `<id>.pub.raw` (RAW 32 byte, per il keyring del
dispositivo).

## 3. Incorpora la chiave pubblica grezza

Il keyring del dispositivo contiene la chiave **RAW da 32 byte**, mai il PEM
(`ed25519-mini` non può leggere un PEM):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

Il keyring è stabile tra le release (cambia solo in caso di rotazione delle chiavi): su un
re-vendor, **verificalo, non sovrascriverlo**.

## 4. Scrivi la config

Spedisci `config.default` in `<module>/vdlu/` (semina la `config` in Tier-2 alla prima
esecuzione):

```
auto_on_reboot=1
auto_on_webui_open=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
# feed pubblico: firma obbligatoria, downgrade bloccato
profile=hardened
net_policy=any
pubkey_dir=keyring
# apply_busy_file=/data/adb/<modid>/.busy   # OPT-IN: defer APPLY while this path exists (e.g. a running backup)
```

Usa `profile=trusted` solo per una sorgente privata `file://`/SSH (verify best-effort, lo
sha256 di ogni blob viene comunque controllato). Qualsiasi valore diverso dal letterale
`trusted` viene trattato come `hardened` (fail-closed).

## 5. Collega i trigger

**Al reboot** (`auto_on_reboot`): chiama l'engine pre-zygote da `post-fs-data.sh` così i
file in stage (una `.so`, un overlay `/system`, una `sepolicy.rule`) entrano con lo swap
senza un reboot in più:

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

**All'apertura della WebUI** (`auto_on_webui_open`): collega il pannello Updates drop-in
nel tuo `webroot/index.html`:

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
  VDLU.onWebUIOpen();                                             // valuta journal + banner + auto_on_webui_open
  VDLU.mountUpdatesPanel(document.getElementById('b-updates'));  // la scheda "Updates"
</script>
```

(`vdlu.js` / `vdlu.css` sono vendorizzati da `webui/`, una traduzione può essere aggiunta
con `i18n: window.VDLU_I18N_<LANG>`.)

## 6. Firma il feed nel tuo workflow di release

Ad ogni release, pacchettizza l'albero finale del modulo e firma il manifest. Tieni la
chiave privata sulla macchina dell'operatore, mai in CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = path spariti da prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# pubblica ./out/{manifest.json,blobs/} su <source>
```

## 7. Spedisci la baseline

Genera `baseline.json` sull'albero spedito e posizionala in
`<module>/vdlu/baseline.json`. Semina `current.json` su un'installazione pulita così il
dispositivo nasce "corrente" (niente re-fetch). È un **seme locale fidato**: non firmata e
senza chiave, così la CI può costruirla senza mai toccare la chiave di firma:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Non è fatale se assente (il dispositivo parte semplicemente da `0` al primo aggiornamento).

Se pubblichi anche uno `.zip` ridotto (lite) o per-ABI, aggiungici `vdlu/omit` con i path che lascia fuori, uno per riga, così un aggiornamento via feed lo mantiene lite. Vedi [`INTERFACES.md`](INTERFACES.md) sezione 3.

## 8. Pulisci alla disinstallazione

La directory di stato si trova fuori dal modulo, quindi il gestore non la rimuove insieme al modulo. Senza pulizia, le copie di rollback, la cache dei download e il journal restano sul dispositivo, e un'installazione successiva prenderebbe quel journal per proprio. Aggiungi questo a `uninstall.sh`:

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

`config` contiene le scelte dell'utente, quindi è l'unica cosa che resta.

---

Questa è l'intera adozione. `sh -n <module>/vdlu/update.sh` deve passare, testa il
producer e l'engine end-to-end come mostrato in [`PRODUCER.md`](PRODUCER.md) e nel README
principale prima di pubblicare.

<!-- doc-footer -->

---

> _Questa documentazione è stata generata con Claude (Anthropic) ed è gestita da VD171. Correzioni e miglioramenti sono benvenuti, vedi [CONTRIBUTING.md](CONTRIBUTING.md)._
