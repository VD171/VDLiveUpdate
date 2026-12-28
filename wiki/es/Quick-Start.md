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

Esta es la lista de verificación de adopción: cómo incorporar **VDLiveUpdate (VDLU)** en un
módulo de KernelSU / APatch / Magisk. VDLU no es un módulo en sí mismo. Se coloca en
`<module>/vdlu/` y se envía dentro del zip de tu módulo, de modo que un módulo instalado pueda
actualizarse sin flasheo desde un feed firmado que tú publicas.

A lo largo de todo, reemplaza `<id>` con el id de tu clave de firma, `<abi>` con la
ABI(s) del dispositivo que envías (`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), y `<module>`
con el árbol de tu módulo.

Para el razonamiento detrás de cada pieza, ver [[Engine]], [[Producer]], [[WebUI]] y
[[Security and Trust Model]].

## La disposición `vdlu/` dentro del módulo

Este es el árbol exacto que tu módulo lleva después de la adopción:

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

El estado mutable del motor (`config`, `current.json`, journal, lock, cache de blobs)
vive en Tier-2 en `/data/adb/<modid>/vdlu/`, fuera del directorio del módulo.
`config.default` siembra ese `config` Tier-2 en la primera ejecución. Ver [[Engine]] para la
disposición de estado completa.

## 1. Incorporar el motor

Copia el motor, el shim de verificación y el binario verificador por ABI en
`<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh   <module>/vdlu/update.sh
cp engine/vdlu-verify <module>/vdlu/vdlu-verify
cp -r verify/<abi>    <module>/vdlu/verify/<abi>    # ed25519-mini per ABI
```

Envía solo las ABIs que soportas. Tu `customize.sh` puede podar `verify/` hasta
la ABI del dispositivo en el momento de la instalación.

## 2. Generar una clave de firma (una sola vez)

```sh
producer/vdlu-keygen <id> ./keys
```

Esto emite tres archivos:

- `<id>.pem`: la clave privada. Mantenla fuera de todo dispositivo y fuera de cualquier push a repo
  o secreto de CI.
- `<id>.pub`: la clave pública PEM. Solo del lado PC (usada por `vdlu-sign`).
- `<id>.pub.raw`: la clave pública de 32 bytes EN CRUDO, para el keyring del dispositivo.

Ver [[Security and Trust Model]] para por qué importa la división.

## 3. Embeber la clave pública en crudo

El keyring del dispositivo contiene la clave de **32 bytes EN CRUDO**, nunca el PEM. `ed25519-mini`
no puede leer un PEM, de modo que copiar el PEM aquí rompe la verificación en el dispositivo:

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

El keyring es estable a través de las releases: solo cambia en una rotación de clave. En una
re-incorporación, **verifícalo, no lo sobrescribas**.

## 4. Escribir la config

Envía `config.default` en `<module>/vdlu/`. Siembra el `config` Tier-2 en la primera
ejecución:

```
auto_on_reboot=1
auto_on_webui_open=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
profile=hardened        # public feed: signature mandatory, downgrade blocked
net_policy=any
pubkey_dir=keyring
```

Usa `profile=trusted` solo para una fuente privada `file://` o SSH (la verificación es
de mejor esfuerzo allí, pero el sha256 de cada blob aún se comprueba). Cualquier valor distinto
del literal `trusted` se trata como `hardened`, a prueba de fallos. Ver
[[Security and Trust Model]] para la semántica completa de perfiles.

## 5. Conectar los disparadores

**En el reinicio** (`auto_on_reboot`): llama al motor pre-zygote desde
`post-fs-data.sh`, de modo que los archivos de clase reboot por etapas (un `.so`, un overlay de `/system`,
un `sepolicy.rule`) se intercambien sin un reinicio extra:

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

**En la apertura de la WebUI** (`auto_on_webui_open`): conecta el panel de Updates de inserción directa en tu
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

`vdlu.js` y `vdlu.css` se incorporan desde `webui/`. Una traducción se puede agregar
con `i18n: window.VDLU_I18N_<LANG>`. Ver [[WebUI]] para el contrato del panel.

## 6. Firmar el feed en tu flujo de publicación

En cada release, empaqueta el árbol final del módulo y firma el manifiesto. Mantén la clave privada
en la máquina del operador, nunca en CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> \
                    --version-name v<versionCode> --channel stable \
                    [--prev ./prev/manifest.json]      # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

`vdlu-pack` es direccionado por contenido y deduplicante, de modo que publicar es incremental:
los blobs sin cambios nunca se vuelven a subir. Ver [[Producer]] y [[Feed Format]].

## 7. Enviar la baseline

Genera `baseline.json` sobre el árbol enviado y colócalo en
`<module>/vdlu/baseline.json`. Siembra `current.json` en una instalación nueva, de modo que el
dispositivo nace "al día" y no vuelve a descargar su propia versión enviada. Es una
**semilla local confiable**: sin firma y sin clave, de modo que CI puede construirla sin nunca
tocar la clave de firma:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode> --version-name v<versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Es no fatal si está ausente: el dispositivo simplemente parte de la versión `0` en la
primera actualización.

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

Esa es toda la adopción. Antes de enviar, `sh -n <module>/vdlu/update.sh`
debe pasar, y deberías probar el productor y el motor de principio a fin como se muestra en
[[Contributing]] y [[Producer]].
