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

> **Languages:** [English](../QUICKSTART.md) · [العربية](../ar/QUICKSTART.md) · [Čeština](../cs/QUICKSTART.md) · [Deutsch](../de/QUICKSTART.md) · [Español](../es/QUICKSTART.md) · [فارسی](../fa/QUICKSTART.md) · [Français](../fr/QUICKSTART.md) · [हिन्दी](../hi/QUICKSTART.md) · [Bahasa Indonesia](../id/QUICKSTART.md) · [Italiano](../it/QUICKSTART.md) · [日本語](../ja/QUICKSTART.md) · [한국어](../ko/QUICKSTART.md) · [Nederlands](../nl/QUICKSTART.md) · [Polski](../pl/QUICKSTART.md) · Português · [Русский](../ru/QUICKSTART.md) · [Svenska](../sv/QUICKSTART.md) · [ไทย](../th/QUICKSTART.md) · [Türkçe](../tr/QUICKSTART.md) · [Українська](../uk/QUICKSTART.md) · [Tiếng Việt](../vi/QUICKSTART.md) · [中文](../zh/QUICKSTART.md)

---

# Quickstart de adoção do VDLU

Um checklist copia-e-cola para vendorizar o **VDLiveUpdate** num módulo. O VDLU não é um
módulo em si: é largado em `<module>/vdlu/` e vai dentro do zip do seu módulo. Para o
raciocínio completo veja [`INTERFACES.md`](INTERFACES.md) (o contrato de interface),
[`ENGINE.md`](ENGINE.md), [`PRODUCER.md`](PRODUCER.md) e [`WEBUI.md`](WEBUI.md).

Substitua `<id>` pelo id da sua chave de assinatura, `<abi>` pela(s) ABI(s) do device que
você entrega (`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), e `<module>` pela árvore do seu
módulo.

## Layout alvo

Esta é a árvore `vdlu/` exata que o módulo carrega após a adoção:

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

O estado mutável do engine (`config`, `current.json`, journal, lock) vive em
Tier-2, `/data/adb/<modid>/vdlu/`, fora do dir do módulo, `config.default` o semeia
na primeira execução.

## 1. Vendorize o engine

Copie o engine, o shim de verify e o verificador por-ABI para `<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh      <module>/vdlu/update.sh
cp engine/vdlu-verify    <module>/vdlu/vdlu-verify
cp -r verify/ed25519-mini/<abi> <module>/vdlu/verify/<abi>      # ed25519-mini per ABI
```

Entregue só as ABIs que você suporta, `customize.sh` pode podar `verify/` para a ABI do
device no tempo de instalação.

## 2. Gere uma chave de assinatura (uma vez)

```sh
producer/vdlu-keygen <id> ./keys
```

Isso emite `<id>.pem` (privada, mantenha-a fora de todo device e de todo push de repo),
`<id>.pub` (PEM, só PC-side) e `<id>.pub.raw` (RAW 32 bytes, para o keyring do device).

## 3. Embarque a chave pública crua

O keyring do device guarda a chave **RAW de 32 bytes**, nunca o PEM (`ed25519-mini`
não consegue ler um PEM):

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

O keyring é estável entre releases (só muda em rotação de chave): num
re-vendor, **verifique, não sobrescreva**.

## 4. Escreva a config

Entregue `config.default` em `<module>/vdlu/` (semeia o `config` em Tier-2 na primeira execução):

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

Use `profile=trusted` só para uma fonte privada `file://`/SSH (verify best-effort, mas
o sha256 de todo blob ainda é conferido). Qualquer valor que não seja o literal `trusted`
é tratado como `hardened` (fail-closed).

## 5. Ligue os gatilhos

**Ao reiniciar** (`auto_on_reboot`): chame o engine pre-zygote a partir do `post-fs-data.sh`
para que arquivos staged (uma `.so`, um overlay de `/system`, um `sepolicy.rule`) troquem
sem reboot extra:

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

**Na abertura da WebUI** (`auto_on_webui_open`): ligue o painel de Atualizações pronto no seu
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

(`vdlu.js` / `vdlu.css` são vendorizados de `webui/`, uma tradução pode ser adicionada com
`i18n: window.VDLU_I18N_<LANG>`.)

## 6. Assine o feed no seu workflow de release

A cada release, empacote a árvore final do módulo e assine o manifesto. Mantenha a chave
privada na máquina do operador, nunca no CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> --channel stable \
                    [--prev ./prev/manifest.json]        # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

## 7. Entregue a baseline

Gere `baseline.json` sobre a árvore entregue e coloque-a em `<module>/vdlu/baseline.json`.
Ela semeia `current.json` numa instalação limpa para que o device nasça "atualizado" (sem
re-fetch). É uma **semente local confiável**: não-assinada e sem chave, então o CI pode
construí-la sem jamais tocar na chave de assinatura:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Não é fatal se ausente (o device só começa de `0` na primeira atualização).

Se você também publica um `.zip` enxuto (lite) ou por ABI, inclua nele `vdlu/omit` com os paths que ele deixa de fora, um por linha, para que uma atualização pelo feed o mantenha lite. Veja [`INTERFACES.md`](INTERFACES.md) seção 3.

## 8. Limpe na desinstalação

O diretório de estado fica fora do módulo, então o gerenciador não o remove junto com o módulo. Sem limpeza, as cópias de rollback, o cache de download e o journal ficam no aparelho, e uma instalação futura tomaria esse journal como seu. Adicione isto ao `uninstall.sh`:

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

O `config` guarda as escolhas do usuário, por isso é a única coisa que fica.

---

Essa é a adoção inteira. `sh -n <module>/vdlu/update.sh` deve passar, teste o
producer e o engine ponta a ponta como mostrado em [`PRODUCER.md`](PRODUCER.md) e no
README raiz antes de entregar.

<!-- doc-footer -->

---

> _Esta documentação foi gerada com o Claude (Anthropic) e é mantida por VD171. Correções e melhorias são bem-vindas, veja [CONTRIBUTING.md](CONTRIBUTING.md)._
