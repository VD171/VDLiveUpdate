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

> **Languages:** [English](../WEBUI.md) · [العربية](../ar/WEBUI.md) · [Čeština](../cs/WEBUI.md) · [Deutsch](../de/WEBUI.md) · [Español](../es/WEBUI.md) · [فارسی](../fa/WEBUI.md) · [Français](../fr/WEBUI.md) · [हिन्दी](../hi/WEBUI.md) · [Bahasa Indonesia](../id/WEBUI.md) · [Italiano](../it/WEBUI.md) · [日本語](../ja/WEBUI.md) · [한국어](../ko/WEBUI.md) · [Nederlands](../nl/WEBUI.md) · [Polski](../pl/WEBUI.md) · Português · [Русский](../ru/WEBUI.md) · [Svenska](../sv/WEBUI.md) · [ไทย](../th/WEBUI.md) · [Türkçe](../tr/WEBUI.md) · [Українська](../uk/WEBUI.md) · [Tiếng Việt](../vi/WEBUI.md) · [中文](../zh/WEBUI.md)

---

# VDLU: Widget WebUI (atualização flashless)

A interface do VDLU (VD Live Update) para uma WebUI de root manager KernelSU/APatch. Vanilla JS, sem framework, sem
build, sem CDN. Drop-in: o `index.html` hospedeiro carrega os 2 arquivos e chama a API.

Convergência: `INTERFACES.md` §9 (WEBUI↔ENGINE), §4 (journal.json), §5 (config).

## Arquivos

| Arquivo | O quê |
|---|---|
| `vdlu.js` | o componente que expõe `window.VDLU` |
| `vdlu.css` | toast de progresso, banner de reboot, aba "Updates" (tema escuro, herda as variáveis do hospedeiro) |
| `demo.html` | página standalone com um `ksu.exec` mockado, abre num navegador, sem device |

## Integração no `index.html` hospedeiro

```html
<link rel="stylesheet" href="vdlu.css">
...
<script src="vdlu.js"></script>
<script>
  VDLU.init({
    moduleDir: '/data/adb/modules/' + MODID,   // $MODULE_DIR
    vdluDir:   '/data/adb/' + MODID + '/vdlu',  // $VDLU_DIR  (Tier-2, outside the module dir)
    modid:     MODID,
    module:    'Demo',                     // name shown in the toast (default: modid)
    exec:   ex,          // (optional) the host's ksu.exec wrapper; see below
    toast:  toast,       // (optional) the host's transient toast
    confirm: askConfirm  // (optional) the host's confirmation modal
  });

  VDLU.onWebUIOpen();                          // on load: evaluates journal + banner + auto_on_webui_open
  VDLU.mountUpdatesPanel(document.getElementById('b-updates'));  // when the "Updates" tab is opened
</script>
```

### O que o hospedeiro precisa definir

- **`moduleDir`** = `$MODULE_DIR` (`/data/adb/modules/<modid>`), onde o engine é vendorizado
  (`vdlu/update.sh`).
- **`vdluDir`** = `$VDLU_DIR` (`/data/adb/<modid>/vdlu`), o estado Tier-2 (`journal.json`, `config`,
  `cancel`).
- **`modid`** = o id do módulo.

O widget monta o comando do engine já carregando o env do contrato (§1):
`VDLU_DIR=… MODULE_DIR=… MODID=… sh $MODULE_DIR/vdlu/update.sh <cmd>`. `run`/`resume` vão para o
**background** (`(… &)`), e o progresso é lido por um poll leve (~1s) de `cat $VDLU_DIR/journal.json`.

### `exec`/`toast`/`confirm` (opcionais)

Se omitidos, o widget usa os seus próprios:
- **`exec(cmd)`** deve retornar uma `Promise` que **resolve** com stdout (rc 0) e **rejeita** com stderr
  (rc≠0), exatamente a assinatura do `ex()` do `webroot/index.html` do Demo. O fallback interno chama
  `ksu.exec(cmd, '{}', cb)` com o mesmo contrato.
- **`toast(msg)`** = uma notificação transiente curta (o fallback injeta seu próprio mini-toast).
- **`confirm(title,msg,ok,danger,fn)`** = um modal (hoje usado só pelo hospedeiro, o widget não exige
  confirmação em nenhum fluxo).

Passar os próprios do hospedeiro faz o widget conversar pela MESMA fila serializada e visuais que o resto da
WebUI.

## API pública (`window.VDLU`)

| Função | Faz |
|---|---|
| `init(opts)` | configura (ver acima). Retorna `window.VDLU`. |
| `onWebUIOpen()` | chame-o no load: mostra o banner se `reboot_pending`, oferece **Resume** se houver uma transação não-terminal, com `auto_on_webui_open=1` roda uma **auto-atualização QUIETA** (um `check()` silencioso primeiro, só dispara `run`+toast persistente se `update && fetch>0`, senão atualizado/à-frente = resultado inline no painel, zero toast). |
| `mountUpdatesPanel(el)` | renderiza a aba "Updates" dentro de `el` (id string ou elemento): **Check for update**, **Update now**, os toggles `auto_on_webui_open`/`auto_on_reboot`/`silent_update`, os campos de boot-retry, o select de **Network** (`net_policy`: Wi-Fi+móvel / só-Wi-Fi / só-móvel) e os campos `source`/`channel`/`profile`. |
| `check()` | roda `update.sh check`, `Promise<{update,from,to,fetch,reboot}>`. |
| `startUpdate()` | dispara `run` no background + um toast de progresso com **Cancel**. |
| `cancel()` | cria `$VDLU_DIR/cancel` (o engine para no ponto seguro). |
| `resume()` | `update.sh resume` + toast (retoma a fase atual). |
| `refreshBanner()` | reavalia o banner persistente de pending-reboot. |

O toast (overlay de canto, não-bloqueante) e o banner (topo, persistente) são injetados pelo widget em
`document.body`. O hospedeiro não precisa de HTML para eles. A aba "Updates" é o único ponto que o hospedeiro aloca (um
`<div>` vazio).

### O fluxo de estados que o toast reflete (journal.json, §4)

`DIFFING → PLANNED → FETCHING → FETCHED → APPLYING → APPLIED_LIVE → (PENDING_REBOOT | DONE)`, `ERROR` a qualquer momento. O
toast mostra **uma barra + `phase done/total · current · bytes`**. Terminais:
- **`DONE`** → toast verde "v&lt;target&gt; aplicado · tudo verificado".
- **`PENDING_REBOOT`** → toast verde + **banner persistente** "⚠️ Reinicie para
  ativar a nova `.so` (vX)". O "x" o dispensa para aquela versão, e com `silent_update=1` ele nunca aparece.
- **`ERROR`** → toast vermelho com o motivo (`journal.error`/stderr). Nunca finge sucesso.
- **Cancelado** → "Cancelado · N/M aplicados · retomável" + um botão **Resume**.

O painel também avisa quando o engine instalado é mais antigo que a tela. A tela pode chegar pelo feed, mas o engine e tudo mais sob `vdlu/` só vêm no `.zip`, então o usuário é convidado a instalar o `.zip` atual uma vez.

## Rodando o demo

Abra `demo.html` num navegador (`xdg-open webui/demo.html`). O `ksu.exec` mockado simula o `update.sh` e
o `journal.json` evoluindo, os botões alternam entre os cenários **LIVE→DONE**, **reboot_pending**, **erro no meio**
e **cancelável**. É o mesmo `vdlu.js`/`vdlu.css` que no device.

## i18n (idioma)

As strings do widget default para **inglês** (neutro para os módulos públicos multi-idioma). O hospedeiro sobrepõe
qualquer chave passando um map no `init`:

```html
<script src="i18n/pt-BR.js"></script>   <!-- defines window.VDLU_I18N_PT_BR -->
<script>VDLU.init({ exec: ex, moduleDir: MOD, vdluDir: VDL, modid: 'x', i18n: window.VDLU_I18N_PT_BR });</script>
```

- Um merge **parcial** é ok: uma chave faltando cai no default inglês.
- As chaves de phase/state são `ph_<phase>` / `st_<STATE>`, o resto é plano (`cancel`, `updateNow`, …).
- O map de chaves completo = o objeto `DEFAULT_I18N` em `vdlu.js` (também exposto como `VDLU.i18n`).
- Uma tradução pronta é fornecida como exemplo trabalhado: `i18n/pt-BR.js`. Novos idiomas = um
  arquivo `i18n/<lang>.js` no mesmo molde, ou o hospedeiro constrói o map a partir do seu próprio sistema de i18n.

## Fonte única (paridade entre módulos)

Estes `vdlu.js`/`vdlu.css` são a **cópia canônica**. Todo módulo que embarca o widget
**re-vendoriza** esta cópia byte-a-byte no seu `webroot/` e **nunca** edita
a sua própria in place. Uma feature nova do widget nasce aqui e flui para baixo por re-vendor, o inverso produz desvio
silencioso (já aconteceu na prática: uma cópia vendorizada ficou para trás e estava sem `net_policy`, o toast
`DEFERRED` e os campos `boot_retry`).

Guardião: [`../tools/widget-parity.sh`](../../tools/widget-parity.sh) acha toda cópia na árvore de fonte e acusa
as que divergem da canônica (só `vdlu.js`/`vdlu.css`, o keyring é "verificar, não copiar").

```sh
tools/widget-parity.sh         # report; exits 1 if there is drift
tools/widget-parity.sh --fix <module-dir>   # re-vendors the divergent ones from the canonical
```

> 🪤 O keyring (`keyring/<id>.pub` RAW 32B) e o engine (`vdlu/update.sh`) têm sua própria cadência de re-vendor,
> este guardião cobre **só o widget WebUI**.

<!-- doc-footer -->

---

> _Esta documentação foi gerada com o Claude (Anthropic) e é mantida por VD171. Correções e melhorias são bem-vindas, veja [CONTRIBUTING.md](CONTRIBUTING.md)._
