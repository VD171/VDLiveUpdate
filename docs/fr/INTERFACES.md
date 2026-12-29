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

> **Languages:** [English](../INTERFACES.md) · [العربية](../ar/INTERFACES.md) · [Čeština](../cs/INTERFACES.md) · [Deutsch](../de/INTERFACES.md) · [Español](../es/INTERFACES.md) · [فارسی](../fa/INTERFACES.md) · Français · [हिन्दी](../hi/INTERFACES.md) · [Bahasa Indonesia](../id/INTERFACES.md) · [Italiano](../it/INTERFACES.md) · [日本語](../ja/INTERFACES.md) · [한국어](../ko/INTERFACES.md) · [Nederlands](../nl/INTERFACES.md) · [Polski](../pl/INTERFACES.md) · [Português](../pt/INTERFACES.md) · [Русский](../ru/INTERFACES.md) · [Svenska](../sv/INTERFACES.md) · [ไทย](../th/INTERFACES.md) · [Türkçe](../tr/INTERFACES.md) · [Українська](../uk/INTERFACES.md) · [Tiếng Việt](../vi/INTERFACES.md) · [中文](../zh/INTERFACES.md)

---

# VDLU : Contrat d'interface (la couture entre les composants)

**Loi de convergence :** chaque composant se conforme à ce fichier. Les pièces doivent
**s'emboîter**. Les signatures CLI, les noms de fichier et les clés JSON ci-dessous sont **immuables** (un
changement implique de s'aligner ici d'abord).

Principes hérités des repos : **sh POSIX pur** sur l'appareil (pas de bashismes, tourne avec toybox/busybox +
`sha256sum`/`gzip`/`base64`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c` de toybox + le `curl` récupéré + le `ed25519-mini` embarqué, mince, sans bundle de
binaires), **zéro commentaire gratuit**, **toujours release**, **rigueur face à l'échec** (transaction
reprenable, rien de faussement "terminé", rien de perdu), **rien de relâché**.

---

## 1. Disposition de l'état (Tier-2, hors du répertoire du module)

```
$VDLU_DIR = /data/adb/<module>/vdlu
  config               # key=value (§5)
  current.json         # manifest of the ACTIVE version (diff base); absent = never updated
  journal.json         # transaction in progress (§4); absent = idle
  cancel               # presence = cancel request (WebUI creates it; engine deletes it on stop)
  lock.d/              # mkdir-lock (flock unworkable on toybox; stale-recovery by PID + its start time)
  blobs/<sha256>       # cache of verified blobs (ORIGINAL content, already decompressed); emptied when the transaction is DONE
  rollback/<version>/<path>   # backup of overwritten files
  staged/<path>.vdlu-new      # REBOOT-hard awaiting swap at boot
  target.json          # PINNED manifest of the in-flight transaction (presence = active transaction; becomes current.json on DONE)
  plan.tsv  plan.del   # engine's internal plan (progress); the WebUI IGNORES it (reads only journal/config/current)
  prop.kept            # published + installed hash of module.prop, when vdlu/omit keeps its updateJson
  target.bak  plan.settled  repair   # target copy, 'live files verified' mark, version to finish after both copies are lost
```
`cancelled:true` dans le journal = l'engine s'est arrêté sur une annulation (un état non terminal, reprenable,
`error` reste null).

Engine vendorisé dans le module : `$MODULE_DIR/vdlu/update.sh` (+ `vdlu-verify`). `$MODULE_DIR =
/data/adb/modules/<module>`. L'engine reçoit via env : `VDLU_DIR`, `MODULE_DIR`, `MODID`.

## 2. CLI de l'engine (composant ENGINE)

`sh update.sh <cmd>` renvoie rc 0 = ok, !=0 = erreur (stderr donne la raison). `check` renvoie toujours 0, et une vérification qui n'a pas pu être faite imprime `{"ok":false,"error":"busy|offline|check_failed"}` :

| cmd | fait |
|---|---|
| `check` | DIFF : télécharge le manifeste, compare, imprime un JSON d'une ligne `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, ne change rien. Appareil EN AVANCE sur le feed (downgrade bloqué) = un état BÉNIN : `{"update":false,"ahead":true,"from":N,"to":M}` + rc0 (jamais "check failed"). rc de do_diff : 2 fetch/parse, 3 verify/meta, 4 ahead, 5 même version, 6 plan non écrit, 7 version installée illisible |
| `run` | cycle complet : DIFF→FETCH→APPLY→COMMIT, respecte `cancel`, écrit la progression dans `journal.json`, applique LIVE, prépare REBOOT-hard |
| `resume` | reprend la transaction de `journal.json` depuis la phase courante (idempotent) |
| `boot` | mode pré-zygote : `resume` + fait le SWAP des `staged/*.vdlu-new` (applique le `.so`), ferme `PENDING_REBOOT`→`DONE` |
| `status` | imprime `journal.json` (ou `{"state":"idle"}`) |
| `cancel` | crée `$VDLU_DIR/cancel` (un `run` en cours s'arrête au prochain point sûr) |

Source des blobs/manifeste : `source` de la config. `<source>` + `/manifest.json`, `/blobs/<sha>`, `/blobs/<sha>.gz`.
`source` commence par `https://` (curl statique récupéré, TLS) ou `file://` (staging local).

## 3. manifest.json (produit par le PRODUCER, consommé par l'ENGINE)

```json
{ "schema":1, "module":"<id>", "version":<int>, "version_name":"<str>", "built":"<ISO8601>",
  "engine_min":5, "key_id":"<str>", "channel":"stable",
  "files":[ {"path":"webroot/index.html","sha256":"<hex64>","size":<int>,"mode":"0644","enc":"raw|gz","class":"live|soft|reboot"} ],
  "delete":["<path>"], "sig":"<base64>" }
```

- `files[]` = l'arbre cible COMPLET. `class` : `live` (webroot/bin/lib/confs/scripts-on-demand/module.prop) ·
  `soft` (service.sh/post-fs-data.sh/boot-completed.sh) · `reboot` (`zygisk/**/*.so`, `system/**`, `*.rule`).
  Par défaut selon le path, ne dégrade jamais `reboot`→`live`.
- `enc` : `gz` (gzip `-9 -n`, déterministe, toybox gunzip sur l'appareil) seulement quand ça compresse bien ET
  que la taille est significative, `sha256` est TOUJOURS du contenu original.
- `sig` : signature du manifeste canonique SANS le champ `sig` (§6).
- **Exclusion de l'ancre de confiance (côté engine, VDLU#2) :** l'engine RETIRE du plan tout path `files[]`/`delete[]` sous `vdlu/` (ses propres `update.sh`/`vdlu-verify`/`verify/*`/`keyring/*`/config), jamais récupéré, appliqué, ni supprimé, même si un feed signé les porte. L'ancre de confiance sur l'appareil ne change que par un re-flash signé complet, pas par le réseau, `vdlu-pack` exclut aussi `vdlu/` côté producer, donc c'est une seconde garde, côté engine, contre une clé de signature ayant fuité.
- **Réduction du plan par ABI (côté engine, VDLU#3) :** le feed est empaqueté à partir du zip universel complet (les 4 ABI `arm64-v8a`/`armeabi-v7a`/`x86`/`x86_64`), mais `customize.sh` élague chaque installation jusqu'à la SEULE ABI utilisée par l'appareil. L'engine détecte cette unique ABI sur l'appareil (celle dont `bin/<abi>`, `vdlu/verify/<abi>`, `verify/<abi>`, `lib/<abi>` ou `zygisk/<abi>.so` est présent sous `MODULE_DIR`, sinon `getprop ro.product.cpu.abi`) et RETIRE du plan tout path portant un segment d'ABI connue qui N'EST PAS celle de l'appareil, de sorte qu'une installation élaguée à une seule ABI n'est pas ramenée vers l'arborescence universelle complète (~255 MiB). ⛔ **DUR : il s'agit UNIQUEMENT d'une réduction du plan (elle n'ajoute ni ne modifie jamais un path) et elle s'exécute APRÈS `validate_plan`, donc les contrôles de sécurité voient toujours le manifeste COMPLET.** Elle ne peut pas masquer une mise à jour malveillante des fichiers de l'ABI de l'appareil ni des fichiers indépendants de l'ABI. **Sûr en cas d'échec :** si l'ABI ne peut pas être détectée, rien n'est retiré (comportement inchangé). Le feed reste empaqueté en version universelle complète (aucun changement dans `vdlu-pack`).
  Une seconde ABI que l'appareil exécute aussi (`ro.product.cpu.abilist`) reste dans le plan uniquement sous `zygisk/`, d'où le système charge la bibliothèque dans chaque application, de sorte qu'une bibliothèque Zygisk 32 bits à côté de la 64 bits est mise à jour elle aussi.

**`.zip` allégés (lite) et par ABI (`vdlu/omit`).** Le feed est empaqueté à partir de l'arbre complet. Un `.zip` qui laisse
volontairement des fichiers de côté embarque `vdlu/omit`, un path ou motif shell par ligne (`#` commence un commentaire). Une
mise à jour par le feed saute les fichiers listés qui ne sont pas sur l'appareil, met à jour ceux qui y sont et conserve
l'`updateJson` installé dans `module.prop`. Une liste vide, ou ne contenant que des commentaires, conserve seulement
l'`updateJson`. Comme tout ce qui est sous `vdlu/`, il ne change que par un flash, et `vdlu-pack` ne le met jamais dans le feed.

## 4. journal.json (l'ENGINE écrit, la WEBUI lit, le contrat de progression)

```json
{ "schema":1, "module":"<id>", "target":<version>, "from":<version>,
  "phase":"diff|fetch|apply|commit", "state":"DIFFING|PLANNED|FETCHING|FETCHED|APPLYING|APPLIED_LIVE|PENDING_REBOOT|DONE|ERROR|DEFERRED",
  "total":<int>, "done":<int>, "current":"<path>", "bytes":<int>, "reboot_pending":bool,
  "cancelled":bool, "error":"<str|null>", "updated":"<ISO8601>",
  "items":[ {"path":"<p>","sha256":"<h>","class":"<c>","st":"pending|fetched|applied|staged|skipped"} ] }
```

Machine à états (ordre fixe) : `DIFFING→PLANNED→FETCHING→FETCHED→APPLYING→APPLIED_LIVE→(PENDING_REBOOT|DONE)`.
`DONE` seulement une fois qu'un re-hash de TOUT correspond. Un REBOOT-hard préparé ⇒ `PENDING_REBOOT` (pas
`DONE`). Sorties de la phase `fetch` : `ERROR` (échec dur) ou `DEFERRED` (net_policy a bloqué le téléchargement,
bénin/reprenable, pas une erreur). `DEFERRED` termine aussi un run dont le module est occupé (`current` = `module busy`)
ou a un `.zip` en attente du redémarrage (`current` = `zip waiting for the reboot`).

Chaque `run`/`resume` se termine par un état final, même s'il s'arrête au diff : `ERROR` (`error` vaut `offline` ou la raison), ou `DONE` avec `phase:"diff"` quand il n'y avait rien à appliquer. Un module occupé (`apply_busy_file`) se termine en `DEFERRED`.

## 5. config (key=value, un par ligne, éditable dans la WEBUI)

```
auto_on_webui_open=0
auto_on_reboot=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
# trusted | hardened. CODE DEFAULT (line absent) = hardened (fail-closed)
profile=trusted
# any (Wi-Fi+mobile) | wifi (Wi-Fi only) | mobile (mobile only) - gates the DOWNLOAD by network type
net_policy=any
# ⚠️ SUPERSEDED by net_policy (not consumed by the engine)
allow_metered=0
# WEBUI-ONLY (not consumed by the engine): 1 = suppress the update bar (reboot banner);
# the update still applies in the background. The bar's per-version "x" dismissal is
# persisted WebUI-side (localStorage, per-module), so it survives a WebUI restart.
silent_update=0
# relative to $MODULE_DIR/vdlu (keyring of pubkeys for verify)
pubkey_dir=keyring
# ALLOWLIST of accepted MODULE-UPDATE signing key id(s), comma-separated (rotation).
# UNSET = default-safe: a single-key keyring accepts only that one key; a MULTI-key
# keyring (one that also ships a fingerprint-feed key) MUST pin its module key here.
key_id=
# empty = auto-detect of the Android trust store; set a path to override
ca_path=
# empty = auto-build a CA bundle from the trust store; set a path to a bundle to override
ca_cert=
# empty = derived from source (.../vdlu-tools); feed of the static curl
tools_source=
# OPT-IN: absolute path the host module touches during its own operations (e.g. a
# backup). While it EXISTS, APPLY is deferred to the next trigger (blobs already
# fetched, no re-download) so an update never swaps module files mid-operation. UNSET = off.
apply_busy_file=
# seconds between probes when BOOT finds the device offline (floor 5s)
boot_retry_interval=30
# ceiling of the PATIENT retry (AWAKE-time) only at boot; 0 = off. Battery-safe (no wakelock,
# no held lock, route probe never wakes the radio) -> a generous ceiling is ~free
boot_retry_minutes=0
```

**Retry au boot (offline), PATIENT, sans danger pour la batterie :** seulement au `boot` (jamais sur
check/auto-open). Si le fetch du manifeste échoue pour cause de RÉSEAU (`fetch_offline` classe selon l'exit du
fetcher), il attend et réessaie jusqu'au succès OU l'épuisement de `boot_retry_minutes` de temps AWAKE. Un design
qui **ne tient rien et ne draine pas** :
- **Zéro wakelock :** entre les essais c'est `sleep`, qui se fige en deep-sleep → l'appareil dort normalement
  (~zéro batterie), le retry se met en pause et reprend une fois que l'appareil est déjà réveillé.
- **Zéro lock tenu :** `acquire_lock_try`+release ENTRE les essais (ne tient pas le lock pendant l'attente) →
  `run`/check manuel ne bloquent jamais, si un run manuel prépare un TARGET entre-temps, le boot s'efface.
- **Ne réveille pas la radio pour rien :** un sondage `net_allowed` (via `net_type`/`ip route get`, une recherche
  de route du noyau qui respecte le policy-routing d'Android, pas de paquet) contrôle chaque essai, il ne
  dépense un fetch qu'une fois le réseau apparu.
- Ne réessaie JAMAIS un échec déterministe (manifeste/sig/downgrade). `--connect-timeout 15` sur le fetch (ne se
  bloque pas sur un portail captif). `boot` termine le swap du `.so` avant zygote (le hook l'attend jusqu'à 6 s), donc avec `boot_retry_minutes>0`, une source http et aucun réseau, l'engine continue d'essayer en arrière-plan pendant cette durée au plus, et le boot de l'appareil ne l'attend pas.
- ⛔ **DUR : activer `boot_retry_minutes>0` exige l'engine PATIENT** (celui avec
  `net_allowed`+`acquire_lock_try`). Le retry de boot PRÉCÉDENT (tient le lock toute la
  fenêtre + réessaie un curl aveugle offline) **DRAINE la batterie/réveille la radio**. Activer le retry dans un
  vieil engine est un footgun. En l'activant, vendorise l'engine actuel.

**`net_policy` (any|wifi|mobile) :** contrôle le **TÉLÉCHARGEMENT** par type de réseau. `net_type()` classe la
sortie de `ip route get` (iface cellulaire `rmnet`/`ccmni` = mobile, tout le reste = wifi, et un clat `v4-<iface>` compte comme son iface de base, recherche du
noyau, pas de paquet). `net_allowed()` compare contre `net_policy` et contrôle `do_fetch` (blobs) + le sondage du
retry de boot patient. Le **check du manifeste reste libre** (minuscule → l'UI signale une mise à jour sur
n'importe quel réseau), seul le téléchargement attend le réseau autorisé. Un téléchargement sur un réseau non
autorisé = l'état **`DEFERRED`** dans le journal (PAS ERROR, un toast INFO bleu doux "en attente du réseau X",
plan/target persistent, il reprend au prochain check/boot sur le bon réseau). `net_policy` **remplace**
`allow_metered` (qui n'a jamais été consommé). (`file://` n'est jamais contrôlé).

## 6. Signature (le PRODUCER signe sur le PC via openssl, l'ENGINE vérifie sur l'appareil via ed25519-mini)

- Canonicalisation : le manifeste SANS `sig`, clés triées, JSON compact (sans espaces superflus), UTF-8.
  Ce qui est signé/vérifié = le `sha256` hex de cette forme canonique (donne un déterminisme inter-outils).
- `producer/vdlu-sign <manifest.json> <privkey.pem> <key_id>` → injecte `key_id` + `sig` (base64 de la signature ed25519 du sha256 canonique) dans le manifeste, in place.
- `engine/vdlu-verify <manifest.json> <keyring_dir>` → rc 0 si la `sig` correspond à la pubkey `<key_id>.pub` du
  keyring (SLIM : pubkey **RAW 32 octets**). En interne, pas d'openssl : toybox `sha256sum`/`base64 -d` + le
  binaire `ed25519-mini` embarqué (CLI `ed25519-mini <pub32> <msg> <sig64>`, rc 0=valide/1=invalide/2=usage).
  rc!=0 = rejet. **`profile=hardened` ⇒ verify obligatoire, échec = abandon.**
  `profile=trusted` ⇒ verify est best-effort (source déjà de confiance via SSH), mais le hash de chaque blob est TOUJOURS vérifié.
- **Allowlist de clé de module-update (fail-closed, avant la sélection de la pubkey) :** le `key_id` du manifeste doit être une clé MODULE-UPDATE acceptée avant que `<key_id>.pub` soit sélectionnée. Le `key_id` de la config (§5) est cette allowlist. Un keyring peut AUSSI porter une clé de moindre confiance (p. ex. une clé de fingerprint-feed, automatisée, compte différent), sans l'allowlist, un manifeste signé par cette clé se vérifierait et appliquerait une mise à jour root flashless complète en cas de fuite. `verify_manifest` l'impose dans les DEUX profiles et passe l'ensemble résolu à `vdlu-verify` via l'env `VDLU_KEYID_ALLOW` (pour que le vérificateur standalone soit d'accord). Non défini est sûr par défaut (keyring à une clé : cette clé seulement, keyring multiclé : rejeté tant que `key_id` n'est pas épinglé). La racine de confiance du fingerprint-feed est un chemin SÉPARÉ, avec sa propre clé épinglée, et n'est pas affectée.
- `producer/vdlu-keygen <id> <out>` → génère `<id>.pem` (priv) + `<id>.pub` (PEM, pour le tooling sur le PC) +
  `<id>.pub.raw` (**RAW 32B** = le `<id>.pub` du keyring slim sur l'appareil). openssl `genpkey -algorithm ed25519`.

## 7. Vérification du blob (ENGINE)

Télécharge `<source>/blobs/<sha>` (ou `.gz` si `enc=gz`), écrit `.part`, si `gz` décompresse (`gunzip`),
vérifie `sha256sum` == le `sha256` du manifeste, correspond → `mv` atomique vers `$VDLU_DIR/blobs/<sha>`. 3
échecs sur le même blob = abandonne la phase (rien d'appliqué). Un blob déjà dans `$VDLU_DIR/blobs/<sha>` avec un
hash ok = saute le téléchargement.

## 8. APPLY par classe (ENGINE)

- `live`/`soft` : sauvegarde `rollback/<v>/<path>` → écrit `$MODULE_DIR/<path>.vdlu-tmp` depuis le blob → `chmod mode` →
  `rename` atomique par-dessus la cible. Déjà au hash cible = skip. (Dans la variante Zygisk l'écriture va dans le
  répertoire monté = merge par fichier, jamais de `rm -rf` du répertoire.)
- `reboot` : matérialise dans `$VDLU_DIR/staged/<path>.vdlu-new` (ne touche PAS le vivant). Le swap est au `boot`.
- `delete[]` : sauvegarde → suppression. Fichiers et liens seulement : un répertoire est conservé, il peut contenir des fichiers de l'utilisateur.

## 9. WEBUI ↔ ENGINE (composant WEBUI)

- Déclenche : `ksu.exec("sh $MODULE_DIR/vdlu/update.sh run")` (en arrière-plan).
- Progression : un poll léger `ksu.exec("cat $VDLU_DIR/journal.json")` toutes les ~1s, rend `{phase,state,total,done,current,bytes}`.
- Vivacité : journal absent pendant 8 ticks ⇒ "pas de réponse". Journal FIGÉ (mêmes valeurs) pendant 20 ticks (5 ticks pendant `DIFFING`) ⇒ vérifie `lock.d` et son pid : vivant = continue (fetch lent d'1 blob), mort = erreur + Resume. Sans cela, un run mort en plein fetch figerait le toast sur "mise à jour". Un journal laissé par un run PRÉCÉDENT n'est pas une réponse à un nouveau : le lancement le renvoie, et le poll l'ignore jusqu'à ce qu'il change ou que l'engine ait disparu.
- Cancel : `ksu.exec("touch $VDLU_DIR/cancel")`. La commande de lancement supprime d'abord une éventuelle demande restante, et l'engine l'efface quand la transaction se termine.
- Config : lit/écrit `$VDLU_DIR/config` (key=value) dans un onglet "Updates". Une seule écriture à la fois, chacune à partir d'une lecture fraîche et finalisée par un rename, et jamais si cette lecture a échoué. Les commentaires et les clés inconnues sont conservés.
- Toast : barre + `phase done/total · current`, à la fin avec `reboot_pending` ⇒ un bandeau persistant "redémarrer pour activer le .so".
- Barre de mise à jour (bandeau de redémarrage) : elle se ferme avec le "x", et cette fermeture est mémorisée côté WebUI (localStorage, par module, avec la version cible comme clé), donc elle survit à un redémarrage de la WebUI. Une version ULTÉRIEURE réaffiche la barre. Le toggle de config `silent_update` (panneau Updates) supprime entièrement la barre, mais la mise à jour s'applique quand même.
- Auto-open (`auto_on_webui_open=1`) : fait d'abord un `check()` SILENCIEUX (sans toast de progression), ne déclenche le `run`+toast persistant que si `update && fetch>0`. À jour/en avance/rien de neuf = un résultat inline dans le panneau, zéro toast résiduel. Non intrusif comme le bouton manuel (le toast n'apparaît que quand il y a un vrai téléchargement). Le bootstrap de curl est unique.

## 10. Adoption dans un module hôte (ADOPTION) : le câblage à appliquer par l'adoptant

Vendoriser VDLU dans un module revient à appliquer une série de snippets à copier-coller, ce n'est pas un composant qui tourne.
[`docs/QUICKSTART.md`](QUICKSTART.md) est la checklist pas à pas, et elle couvre :
- le hook `auto_on_reboot` dans `post-fs-data`/`service.sh` (pré-zygote → `update.sh boot`) et `auto_on_webui_open`.
- les défauts de `config` + le keyring embarqué + la vendorisation (`<module>/vdlu/`).
- le câblage du panneau WebUI et les étapes `vdlu-pack` + `vdlu-sign` + `baseline.json` côté release.

## 11. Toolchain récupéré + baseline (SLIM, Approche B)

**Disposition dans le module (zip) :** `vdlu/{update.sh, vdlu-verify, config.default, keyring/<id>.pub (RAW 32B),
verify/<abi>/ed25519-mini, baseline.json}`. **PAS** de `bin/` (openssl/curl/zstd). `customize.sh` peut élaguer
`verify/` jusqu'à l'ABI de l'appareil (`vdlu-verify` trouve le mini à `<dir>/ed25519-mini` OU `<dir>/verify/<abi>/ed25519-mini`).

**ed25519-mini** (binaire embarqué, verify seul) : `ed25519-mini <pubkey32> <msg> <sig64>` → rc 0=valide,
1=invalide, 2=usage/IO. msg = les octets signés exacts (ne re-hashe PAS). TweetNaCl PD, un binaire par ABI lié uniquement à bionic, PROVENANCE.

**tools-feed** (profil public/https seulement) : servi à `<tools_source>` (défaut dérivé : remplace le dernier
segment de `source` par `vdlu-tools`, p. ex. `https://<user>.github.io/<repo>/vdlu-tools`). Contient :
- `tools-manifest.json`: un manifeste `vdlu-pack` SIGNÉ sur l'arbre `<abi>/curl`, épinglant le `sha256` de
  chaque curl (même clé `release-2026`).
- `<abi>/curl`: le curl **statique** RAW (autonome, ~1.5MB, curl 8.24.0 + mbedTLS, API 26). 🪤 mbedTLS ne porte PAS de
  CA bundle : `fetch_url` passe `--capath` (auto-détection du trust store d'Android : `/system/etc/security/cacerts`
  → APEX conscrypt, `ca_path` surcharge). Pas de capath = erreur 60. L'intégrité est l'ed25519, le cert-check est défense en profondeur.

**install-tool** (ENGINE) : `update.sh install-tool <abi>` lit `$VDLU_DIR/.work/{tools-manifest.json, tool.<abi>}`
(la WEBUI le télécharge via `fetch()` et l'écrit là), **vérifie la signature du tools-manifest (ed25519-mini,
OBLIGATOIRE dans tout profil)** + le hash du curl == manifeste + le fait qu'il tourne sur cet appareil, et seulement alors l'installe à `$VDLU_DIR/tools/<abi>/curl` (0755).
Le curl tourne en root → sig+hash avant exec ferme le RCE. Persiste en Tier-2 : jamais re-téléchargé (sauf à la désinstallation).

**fetch-bootstrap** (WEBUI, `ensureToolchain()`) : tourne avant check/run/resume. `file://` = no-op, curl DÉJÀ
disponible (Tier-2, OU `module/bin/<abi>/curl` d'un module **auto-empaqueté**, OU système) = no-op
(VDLU réutilise le curl existant), seul `https` **sans aucun curl** télécharge curl + tools-manifest via la webview, les
écrit dans `.work` (base64 en morceaux via `ksu.exec`), appelle `install-tool`. Confiance = la vérification sur l'appareil, pas le téléchargement.

> 🪤 **Slim (fetch-bootstrap) ≠ obligatoire.** Un module dont le `bin/` existe pour SES PROPRES fonctions (p. ex.
> il empaquète restic/rclone/age/tar/curl...) **ne** s'allège **pas** à ~2MB ni ne télécharge curl. VDLU adopte
> l'engine slim (gz, mini, baseline, fixes) et **réutilise** le toolchain embarqué. Seuls les modules sans leur
> propre toolchain gagnent les ~2MB.

**baseline.json** (fix from:0) : la release copie le `manifest.json` NON SIGNÉ de la version livrée vers
`vdlu/baseline.json` (il arrive dans le `.zip` flashé, donc il n'a besoin d'aucune clé), à une installation fraîche l'engine sème `current.json` à partir de lui (`init_paths`,
seulement si absent) → l'appareil naît "à jour", sans auto-mise-à-jour de lui-même et sans re-fetch.

<!-- doc-footer -->

---

> _Cette documentation a été générée avec Claude (Anthropic) et est maintenue par VD171. Les corrections et améliorations sont les bienvenues, voir [CONTRIBUTING.md](CONTRIBUTING.md)._
