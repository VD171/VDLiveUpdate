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

> **Languages:** [English](../WEBUI.md) · [العربية](../ar/WEBUI.md) · [Čeština](../cs/WEBUI.md) · [Deutsch](../de/WEBUI.md) · [Español](../es/WEBUI.md) · [فارسی](../fa/WEBUI.md) · Français · [हिन्दी](../hi/WEBUI.md) · [Bahasa Indonesia](../id/WEBUI.md) · [Italiano](../it/WEBUI.md) · [日本語](../ja/WEBUI.md) · [한국어](../ko/WEBUI.md) · [Nederlands](../nl/WEBUI.md) · [Polski](../pl/WEBUI.md) · [Português](../pt/WEBUI.md) · [Русский](../ru/WEBUI.md) · [Svenska](../sv/WEBUI.md) · [ไทย](../th/WEBUI.md) · [Türkçe](../tr/WEBUI.md) · [Українська](../uk/WEBUI.md) · [Tiếng Việt](../vi/WEBUI.md) · [中文](../zh/WEBUI.md)

---

# VDLU : Widget WebUI (mise à jour flashless)

L'interface VDLU (VD Live Update) pour une WebUI de root manager KernelSU/APatch. Vanilla JS, pas de framework,
pas de build, pas de CDN. Drop-in : l'`index.html` hôte charge les 2 fichiers et appelle l'API.

Convergence : `INTERFACES.md` §9 (WEBUI↔ENGINE), §4 (journal.json), §5 (config).

## Fichiers

| Fichier | Quoi |
|---|---|
| `vdlu.js` | le composant : expose `window.VDLU` |
| `vdlu.css` | toast de progression, bandeau de reboot, onglet "Updates" (thème sombre, hérite des variables de l'hôte) |
| `demo.html` | page standalone avec un `ksu.exec` mocké, s'ouvre dans un navigateur, sans appareil |

## Intégration dans l'`index.html` hôte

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

### Ce que l'hôte doit définir

- **`moduleDir`** = `$MODULE_DIR` (`/data/adb/modules/<modid>`), où l'engine est vendorisé
  (`vdlu/update.sh`).
- **`vdluDir`** = `$VDLU_DIR` (`/data/adb/<modid>/vdlu`), l'état Tier-2 (`journal.json`, `config`,
  `cancel`).
- **`modid`** = l'id du module.

Le widget assemble la commande de l'engine portant déjà l'env du contrat (§1) :
`VDLU_DIR=… MODULE_DIR=… MODID=… sh $MODULE_DIR/vdlu/update.sh <cmd>`. `run`/`resume` vont en
**arrière-plan** (`(… &)`), et la progression est lue par un poll léger (~1s) de `cat $VDLU_DIR/journal.json`.

### `exec`/`toast`/`confirm` (optionnels)

Si omis, le widget utilise les siens :
- **`exec(cmd)`** doit retourner une `Promise` qui **résout** avec stdout (rc 0) et **rejette** avec stderr
  (rc≠0), exactement la signature du `ex()` du `webroot/index.html` de la Demo. Le fallback interne appelle
  `ksu.exec(cmd, '{}', cb)` avec le même contrat.
- **`toast(msg)`** = une notification transitoire courte (le fallback injecte son propre mini-toast).
- **`confirm(title,msg,ok,danger,fn)`** = un modal (aujourd'hui utilisé seulement par l'hôte, le widget n'exige
  aucune confirmation dans aucun flux).

Passer ceux de l'hôte fait parler le widget à travers la MÊME file sérialisée et les mêmes visuels que le reste
de la WebUI.

## API publique (`window.VDLU`)

| Fonction | Fait |
|---|---|
| `init(opts)` | configure (voir ci-dessus). Retourne `window.VDLU`. |
| `onWebUIOpen()` | appelle-la au chargement : montre le bandeau si `reboot_pending`, offre **Resume** s'il y a une transaction non terminale, avec `auto_on_webui_open=1` elle lance une **auto-mise-à-jour SILENCIEUSE** (un `check()` silencieux d'abord, ne déclenche `run`+toast persistant que si `update && fetch>0`, sinon à jour/en avance = résultat inline dans le panneau, zéro toast). |
| `mountUpdatesPanel(el)` | rend l'onglet "Updates" dans `el` (id string ou élément) : **Check for update**, **Update now**, les toggles `auto_on_webui_open`/`auto_on_reboot`/`silent_update`, les champs de boot-retry, le select **Network** (`net_policy` : Wi-Fi+mobile / Wi-Fi seul / mobile seul) et les champs `source`/`channel`/`profile`. |
| `check()` | lance `update.sh check` ; `Promise<{update,from,to,fetch,reboot}>`. |
| `startUpdate()` | déclenche `run` en arrière-plan + un toast de progression avec **Cancel**. |
| `cancel()` | crée `$VDLU_DIR/cancel` (l'engine s'arrête au point sûr). |
| `resume()` | `update.sh resume` + toast (reprend la phase courante). |
| `refreshBanner()` | re-évalue le bandeau persistant de pending-reboot. |

Le toast (overlay de coin, non bloquant) et le bandeau (en haut, persistant) sont injectés par le widget dans
`document.body`. L'hôte n'a besoin d'aucun HTML pour eux. L'onglet "Updates" est le seul point que l'hôte alloue
(un `<div>` vide).

### Le flux d'états que le toast reflète (journal.json, §4)

`DIFFING → PLANNED → FETCHING → FETCHED → APPLYING → APPLIED_LIVE → (PENDING_REBOOT | DONE)`, `ERROR` à tout moment. Le
toast montre **une barre + `phase done/total · current · bytes`**. Terminaux :
- **`DONE`** → toast vert "v&lt;target&gt; appliqué · tout vérifié".
- **`PENDING_REBOOT`** → toast vert + **bandeau persistant** "⚠️ Reboot to
  activate the new `.so` (vX)". Le "x" le ferme pour cette version, et avec `silent_update=1` il ne s'affiche jamais.
- **`ERROR`** → toast rouge avec la raison (`journal.error`/stderr). Ne feint jamais le succès.
- **Annulé** → `Annulé · N/M appliqués · reprenable` + un bouton **Resume**.

Le panneau avertit aussi quand l'engine installé est plus ancien que l'écran. L'écran peut arriver par le feed, mais l'engine et tout le reste sous `vdlu/` ne viennent que dans le `.zip`, l'utilisateur est donc invité à installer une fois le `.zip` actuel.

## Lancer la démo

Ouvre `demo.html` dans un navigateur (`xdg-open webui/demo.html`). Le `ksu.exec` mocké simule `update.sh` et le
`journal.json` qui évolue, les boutons alternent entre les scénarios **LIVE→DONE**, **reboot_pending**, **erreur
en cours** et **annulable**. C'est le même `vdlu.js`/`vdlu.css` que sur l'appareil.

## i18n (langue)

Les chaînes du widget sont par défaut en **anglais** (neutre pour les modules publics multilingues). L'hôte
surcharge n'importe quelle clé en passant un map dans `init` :

```html
<script src="i18n/pt-BR.js"></script>   <!-- defines window.VDLU_I18N_PT_BR -->
<script>VDLU.init({ exec: ex, moduleDir: MOD, vdluDir: VDL, modid: 'x', i18n: window.VDLU_I18N_PT_BR });</script>
```

- Un merge **partiel** convient : une clé manquante retombe sur le défaut anglais.
- Les clés de phase/state sont `ph_<phase>` / `st_<STATE>`, le reste est plat (`cancel`, `updateNow`, …).
- Le map complet des clés = l'objet `DEFAULT_I18N` dans `vdlu.js` (aussi exposé comme `VDLU.i18n`).
- Une traduction prête est fournie comme exemple travaillé : `i18n/pt-BR.js`. Nouvelles langues = un fichier
  `i18n/<lang>.js` dans le même moule, ou l'hôte construit le map depuis son propre système i18n.

## Source unique (parité entre modules)

Ces `vdlu.js`/`vdlu.css` sont la **copie canonique**. Chaque module qui embarque le widget
**re-vendorise** cette copie octet pour octet dans son `webroot/` et n'édite **jamais**
la sienne in place. Une nouvelle fonction du widget naît ici et descend par re-vendor, l'inverse produit un
drift silencieux (c'est arrivé en pratique : une copie vendorisée a pris du retard et il lui manquait
`net_policy`, le toast `DEFERRED` et les champs `boot_retry`).

Gardien : [`../tools/widget-parity.sh`](../../tools/widget-parity.sh) trouve chaque copie dans l'arbre source et accuse
celles qui divergent de la canonique (seulement `vdlu.js`/`vdlu.css`, le keyring est "vérifier, pas copier").

```sh
tools/widget-parity.sh         # report; exits 1 if there is drift
tools/widget-parity.sh --fix <module-dir>   # re-vendors the divergent ones from the canonical
```

> 🪤 Le keyring (`keyring/<id>.pub` RAW 32B) et l'engine (`vdlu/update.sh`) ont leur propre cadence de
> re-vendor, ce gardien couvre **seulement le widget WebUI**.

<!-- doc-footer -->

---

> _Cette documentation a été générée avec Claude (Anthropic) et est maintenue par VD171. Les corrections et améliorations sont les bienvenues, voir [CONTRIBUTING.md](CONTRIBUTING.md)._
