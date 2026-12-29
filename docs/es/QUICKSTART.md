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

> **Languages:** [English](../QUICKSTART.md) · [العربية](../ar/QUICKSTART.md) · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · Español · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · [Bahasa Indonesia](../id/QUICKSTART.md) · [Italiano](../it/QUICKSTART.md) · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · [Português](../pt/QUICKSTART.md) · [Русский](../ru/QUICKSTART.md) · [Svenska](../sv/QUICKSTART.md) · [ไทย](../th/QUICKSTART.md) · [Türkçe](../tr/QUICKSTART.md) · [Українська](../uk/QUICKSTART.md) · [Tiếng Việt](../vi/QUICKSTART.md) · [中文](../zh/QUICKSTART.md)

---

# Quickstart de adopción de VDLU

Una checklist de copiar y pegar para vendorizar **VDLiveUpdate** en un módulo. VDLU no es un
módulo en sí: se deja en `<module>/vdlu/` y viaja dentro del zip de tu módulo.
Para el rationale completo ver [`INTERFACES.md`](INTERFACES.md) (el contrato de costura),
[`ENGINE.md`](ENGINE.md), [`PRODUCER.md`](PRODUCER.md) y [`WEBUI.md`](WEBUI.md).

Reemplaza `<id>` por el id de tu clave de firma, `<abi>` por la(s) ABI(s) de dispositivo que entregas
(`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), y `<module>` por tu árbol de módulo.

## Layout objetivo

Este es el árbol `vdlu/` exacto que el módulo lleva tras la adopción:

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

El estado mutable del engine (`config`, `current.json`, journal, lock) vive en
Tier-2, `/data/adb/<modid>/vdlu/`, fuera del dir del módulo, `config.default` lo siembra
en el primer run.

## 1. Vendorizar el engine

Copia el engine, el verify shim y el verificador por-ABI dentro de `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

Entrega solo las ABIs que soportas, `customize.sh` puede podar `verify/` a la ABI del
dispositivo en el momento de la instalación.

## 2. Generar una clave de firma (una sola vez)

```sh
producer/vdlu-keygen <id> ./keys
```

Esto emite `<id>.pem` (privada, mantenla fuera de todo dispositivo y de cualquier push a repo),
`<id>.pub` (PEM, solo del lado PC) y `<id>.pub.raw` (RAW de 32 bytes, para el keyring del dispositivo).

## 3. Embeber la clave pública raw

El keyring del dispositivo guarda la clave **RAW de 32 bytes**, nunca el PEM (`ed25519-mini`
no puede leer un PEM):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

El keyring es estable entre releases (solo cambia en la rotación de clave): en un
re-vendor, **verifica, no sobrescribas**.

## 4. Escribir la config

Entrega `config.default` en `<module>/vdlu/` (siembra el `config` de Tier-2 en el primer run):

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

Usa `profile=trusted` solo para una fuente privada `file://`/SSH (verify best-effort, pero
el sha256 de cada blob se sigue verificando). Cualquier valor que no sea el literal `trusted`
se trata como `hardened` (fail-closed).

## 5. Cablear los triggers

**En reboot** (`auto_on_reboot`): llama al engine pre-zygote desde `post-fs-data.sh`
para que los archivos staged (un `.so`, un overlay de `/system`, un `sepolicy.rule`) entren con
cero reboots extra:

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

**Al abrir la WebUI** (`auto_on_webui_open`): cablea el panel Updates drop-in en tu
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

(`vdlu.js` / `vdlu.css` se vendorizan desde `webui/`, se puede agregar una traducción con
`i18n: window.VDLU_I18N_<LANG>`.)

## 6. Firmar el feed en tu workflow de release

En cada release, empaqueta el árbol final del módulo y firma el manifiesto. Mantén la clave privada
en la máquina del operador, nunca en la CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

## 7. Entregar el baseline

Genera `baseline.json` sobre el árbol entregado y colócalo en `<module>/vdlu/baseline.json`.
Siembra `current.json` en una instalación fresca para que el dispositivo nazca "al día" (sin
re-fetch). Es una **semilla local confiable**: sin firma y sin clave, así que la CI puede construirlo
sin tocar jamás la clave de firma:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

No es fatal si está ausente (el dispositivo simplemente parte de `0` en la primera actualización).

Si también publicas un `.zip` reducido (lite) o por ABI, añádele `vdlu/omit` con los paths que deja fuera, uno por línea, para que una actualización por el feed lo mantenga lite. Ver [`INTERFACES.md`](INTERFACES.md) sección 3.

## 8. Limpia al desinstalar

El directorio de estado vive fuera del módulo, así que el gestor no lo elimina junto con el módulo. Sin limpieza, las copias de rollback, la caché de descargas y el journal se quedan en el dispositivo, y una instalación posterior tomaría ese journal como propio. Añade esto a `uninstall.sh`:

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

`config` guarda las elecciones del usuario, por eso es lo único que se queda.

---

Esa es toda la adopción. `sh -n <module>/vdlu/update.sh` debe pasar, prueba el
producer y el engine de punta a punta como se muestra en [`PRODUCER.md`](PRODUCER.md) y el
README raíz antes de entregar.

<!-- doc-footer -->

---

> _Esta documentación se generó con Claude (Anthropic) y la mantiene VD171. Las correcciones y mejoras son bienvenidas, consulta [CONTRIBUTING.md](CONTRIBUTING.md)._
