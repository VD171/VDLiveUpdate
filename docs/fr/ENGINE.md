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

> **Languages:** [English](../ENGINE.md) · [العربية](../ar/ENGINE.md) · [Čeština](../cs/ENGINE.md) · [Deutsch](../de/ENGINE.md) · [Español](../es/ENGINE.md) · [فارسی](../fa/ENGINE.md) · Français · [हिन्दी](../hi/ENGINE.md) · [Bahasa Indonesia](../id/ENGINE.md) · [Italiano](../it/ENGINE.md) · [日本語](../ja/ENGINE.md) · [한국어](../ko/ENGINE.md) · [Nederlands](../nl/ENGINE.md) · [Polski](../pl/ENGINE.md) · [Português](../pt/ENGINE.md) · [Русский](../ru/ENGINE.md) · [Svenska](../sv/ENGINE.md) · [ไทย](../th/ENGINE.md) · [Türkçe](../tr/ENGINE.md) · [Українська](../uk/ENGINE.md) · [Tiếng Việt](../vi/ENGINE.md) · [中文](../zh/ENGINE.md)

---

# Engine VDLU (`update.sh`)

Client de mise à jour flashless et incrémentale pour les modules KSU/Magisk. Implémente le cycle
`DIFF -> FETCH -> APPLY -> COMMIT` comme une transaction reprenable. Se conforme à `INTERFACES.md` (la loi
de convergence).

sh POSIX pur (mksh/busybox/toybox). **SLIM :** il dépend seulement de toybox (`sha256sum`/`gzip`/`base64`/`date`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c`) +
l'`ed25519-mini` embarqué (verify ed25519, **pas d'openssl sur l'appareil**) + un `curl` statique **récupéré**
à la première mise à jour https (la WebUI fait le `fetch()`, le persiste en Tier-2, et `install-tool` vérifie sa
signature+hash AVANT de l'utiliser). `file://` n'a pas besoin de curl. Zéro dépendance à `jq`.

## Invocation

```sh
VDLU_DIR=/data/adb/<mod>/vdlu MODULE_DIR=/data/adb/modules/<mod> MODID=<mod> \
  sh $MODULE_DIR/vdlu/update.sh <cmd>
```

`rc 0` = ok, `rc != 0` = erreur (raison sur stderr). `vdlu-verify` est livré par un autre composant
(signature dans `INTERFACES.md §6`), l'engine ne fait que l'appeler.

| cmd | fait |
|---|---|
| `check` | DIFF en lecture seule, imprime `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, ne change rien |
| `run` | cycle LIVE complet + prépare REBOOT-hard, respecte `cancel`, progression dans `journal.json` |
| `resume` | reprend la transaction en attente (`target.json`) depuis la phase courante, idempotent, ne fait **pas** le swap du `.so` |
| `boot` | mode pré-zygote : resume **+** swappe les `staged/*.vdlu-new` → ferme `PENDING_REBOOT`→`DONE`. Sans transaction en attente, il lance un cycle neuf et applique tout (y compris le `.so`) en un seul boot |
| `status` | imprime `journal.json` (ou `{"state":"idle"}`) |
| `cancel` | crée `$VDLU_DIR/cancel`, un `run` en cours s'arrête au prochain point sûr |

## Machine à états (journal.json)

```
DIFFING -> PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

`DONE` seulement une fois qu'un re-hash de TOUT correspond. Si un REBOOT-hard a été préparé ⇒
`PENDING_REBOOT` (jamais un `DONE` factice). `ERROR` à tout échec, sans corrompre le module (les fichiers LIVE
appliqués sont revertis depuis `rollback/<v>/`, rien de "à moitié appliqué qui ment là-dessus"). La sortie bénigne
de la phase `fetch` est **`DEFERRED`** : le téléchargement a été différé par `net_policy` (réseau non autorisé),
plan/target persistent et il reprend au prochain check/boot (la WebUI montre un toast info bleu "en attente du
réseau X", pas une erreur). Un `.zip` du module en attente du redémarrage, ou un module occupé, se termine
aussi en `DEFERRED`.

## Garanties de rigueur

- **FETCH :** contrôlé par `net_policy` (any/wifi/mobile, http/https seulement, `file://` jamais). Un réseau
  non autorisé ⇒ `DEFERRED` (reprenable), sans dépenser de données. Ne télécharge que ce qui manque dans
  `<sha>.part` (curl avec `--connect-timeout` + `--speed-time`, ne se bloque jamais), décompresse `gz` (toybox
  `gunzip`), vérifie `sha256sum` == manifeste, `mv` atomique vers `blobs/<sha>`. Un blob cache+ok est sauté. Il
  peut semer le blob depuis un fichier local inchangé (dedup/offline). **3 échecs sur le même blob = la phase
  abandonne sans rien appliquer.** Il ne devient `FETCHED` qu'avec TOUS les blobs du plan présents+vérifiés. À la configuration du toolchain il
  journalise la confiance TLS résolue (chemin de la CA + lisibilité, taille du bundle et nombre de certs) pour
  qu'un `rc 77` de curl au boot soit auto-explicatif dans `boot.log`, il distingue un store vide d'un store
  illisible (le cas du contexte SELinux de boot).
- **APPLY** (seulement depuis `FETCHED`) : `live`/`soft` → sauvegarde vers `rollback/<v>/` → `.vdlu-tmp` → `chmod` → verify →
  `rename` atomique. `reboot` → matérialise dans `staged/<path>.vdlu-new` (ne touche PAS l'inode vivant).
  `delete[]` → sauvegarde → suppression (fichiers et liens, jamais un répertoire). Idempotent (un fichier déjà au hash cible
  est sauté, seul son mode est ajusté quand la version l'a changé). Un échec annule ce qui a été appliqué, chaque fichier par
  copie et rename.
- **COMMIT :** re-hash de chaque `live`/`soft`, seulement alors il écrit `current.json`. Avec des fichiers mis
  en scène ⇒ `PENDING_REBOOT`. `boot` fait `mv -f staged/....vdlu-new $MODULE_DIR/<path>` (pré-zygote) +
  re-vérifie + `DONE`.
- **cancel :** vérifie entre les fichiers (point sûr), supprime le `.vdlu-tmp`/`.part` en vol, efface `cancel`,
  laisse le journal reprenable (`cancelled:true`, `error:null`).
- **mkdir-lock `$VDLU_DIR/lock.d`** sérialise (flock est inutilisable sur toybox, récupération du stale par
  PID). Le retry de boot PATIENT ne tient pas le lock pendant l'attente (`acquire_lock_try`+release entre les
  essais) ni un wakelock, donc sans danger pour la batterie. Un crash/réseau/reboot en cours de route → `resume`/`boot`
  continue.
- `boot` est lancé par post-fs-data, pré-zygote. Quand des fichiers sont préparés, le hook l'attend, jusqu'à 6 s, pour que le swap du `.so` ait lieu avant qu'un processus ne le mappe. Sans rien de préparé, il tourne en arrière-plan. Le retry de boot patient n'intervient qu'avec une source qui n'est pas un fichier (http) ET `boot_retry_minutes>0`, et il tourne en arrière-plan.
- **profile=hardened** ⇒ `vdlu-verify` obligatoire sur le manifeste AVANT usage, échec = abandon, downgrade
  bloqué (version monotone). **trusted** ⇒ verify est best-effort, mais le hash de chaque blob est TOUJOURS vérifié.
  Le downgrade est bloqué ici aussi : pour revenir en arrière, installez l'ancien `.zip`.
- **Allowlist de clé de module-update (les deux profiles) :** `verify_manifest` rejette, fail-closed, tout manifeste dont le `key_id` n'est pas dans l'allowlist `key_id` configurée (voir INTERFACES §5/§6) AVANT que la pubkey soit sélectionnée, de sorte qu'une clé de moindre confiance qui ne fait que résider dans le keyring (p. ex. une clé de fingerprint-feed) ne puisse jamais signer une mise à jour root flashless. Sûr par défaut quand non défini : keyring à une clé = cette clé seulement, keyring multiclé = rejeté tant que `key_id` n'est pas épinglé.
- **Exclusion de l'ancre de confiance (VDLU#2) :** l'engine IGNORE chaque path `vdlu/` dans un plan récupéré (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`, config). Ils ne sont jamais récupérés, appliqués, ni supprimés, même si un feed signé les porte. Un feed ne peut jamais échanger le vérificateur ou la clé de signature sur l'appareil, l'ancre de confiance ne change que par un re-flash signé complet, donc une seule clé de signature ayant fuité ne peut pas persister root par le réseau.
- **Busy-defer (`apply_busy_file`, opt-in) :** avec `apply_busy_file` défini (un path absolu que le module hôte touche pendant ses propres opérations, p. ex. une sauvegarde en cours), APPLY est différé tant que ce path existe, de sorte qu'une mise à jour n'échange jamais les fichiers du module en pleine opération. Les blobs sont déjà récupérés, donc le prochain trigger applique sans re-téléchargement.
- **Un `.zip` en attente du redémarrage :** le gestionnaire garde un `.zip` installé dans `modules_update/<id>` et le met à la place du module au prochain boot, sans comparer les versions. `run` le regarde en premier. Identique au module vivant (l'installeur l'a activé tout de suite) ⇒ il est supprimé, sinon il annulerait la mise à jour. Différent ⇒ `DEFERRED`, et la mise à jour se poursuit après le redémarrage.
- **Retour à un `.zip` plus ancien :** un fichier absent, inchangé depuis `current.json` et non listé dans `vdlu/baseline.json` est arrivé par le feed et a été perdu avec le flash, il est donc récupéré à nouveau. Un fichier que la baseline liste a été retiré par l'installeur et reste absent.
- **Installations allégées (lite) :** `vdlu/omit` liste ce que ce `.zip` laisse de côté, voir INTERFACES §3.
- **Plafonds de taille :** 128 MiB par fichier (`MAX_FILE_BYTES`) et 2 MiB par manifeste (`MAX_MANIFEST_BYTES`), imposés avant lecture dans `update.sh` et `vdlu-verify` (anti decompression-bomb / anti-OOM).
- Dégrade avec grâce : binaire manquant / réseau coupé / disque plein → une erreur claire sur stderr + `state:ERROR`
  dans le journal, sans corrompre le module.

## Parsing JSON sans jq

Un aplatisseur style gron en `awk` (POSIX pur : `substr`/`index`/`gsub`/`split`/`printf` + locals passés comme
paramètres) tokenise le manifeste caractère par caractère et émet une ligne `path<TAB>value` par feuille scalaire
(`files/0/sha256<TAB>ab..`, `version<TAB>6`, `delete/0<TAB>etc/x`). Robuste face à du JSON compact OU
pretty-printed. Le `sh` le consomme avec `grep`/`cut`, le plan par fichier est réassemblé dans un 2e `awk` en TSV
(`class st mode enc sha size path`), qui devient `$VDLU_DIR/plan.tsv`.

## Fichiers d'état (dans `$VDLU_DIR`, Tier-2)

| fichier | rôle |
|---|---|
| `config` | key=value (`source`/`profile`/`channel`/`net_policy`/`key_id`/`apply_busy_file`/`boot_retry_*`/… , voir INTERFACES §5) |
| `current.json` | manifeste de la version ACTIVE (base du diff), absent = jamais mis à jour |
| `target.json` | manifeste épinglé de la transaction en vol (présence = transaction active), devient `current.json` au `DONE` |
| `plan.tsv` / `plan.del` | plan + progression par fichier (st) / paths à supprimer |
| `journal.json` | progression pour la WebUI (régénérée à chaque transition) |
| `blobs/<sha256>` | cache du contenu original vérifié, vidé quand la transaction est `DONE` |
| `rollback/<version>/<path>` | sauvegarde des fichiers écrasés (undo, garde les 3 derniers) |
| `staged/<path>.vdlu-new` | REBOOT-hard en attente de swap au boot |
| `lock.d/` | mkdir-lock (flock inutilisable sur toybox, récupération du stale par PID) |
| `prop.kept` | à quel `module.prop` publié correspond celui qui est installé, quand `vdlu/omit` conserve son `updateJson` |
| `tools/<abi>/curl` | curl statique récupéré (bootstrap slim), persiste à travers les mises à jour |
| `cancel` | demande d'annulation |

<!-- doc-footer -->

---

> _Cette documentation a été générée avec Claude (Anthropic) et est maintenue par VD171. Les corrections et améliorations sont les bienvenues, voir [CONTRIBUTING.md](CONTRIBUTING.md)._
