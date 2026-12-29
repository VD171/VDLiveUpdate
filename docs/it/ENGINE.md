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

> **Languages:** [English](../ENGINE.md) · [العربية](../ar/ENGINE.md) · [Čeština](../cs/ENGINE.md) · [Deutsch](../de/ENGINE.md) · [Español](../es/ENGINE.md) · [فارسی](../fa/ENGINE.md) · [Français](../fr/ENGINE.md) · [हिन्दी](../hi/ENGINE.md) · [Bahasa Indonesia](../id/ENGINE.md) · Italiano · [日本語](../ja/ENGINE.md) · [한국어](../ko/ENGINE.md) · [Nederlands](../nl/ENGINE.md) · [Polski](../pl/ENGINE.md) · [Português](../pt/ENGINE.md) · [Русский](../ru/ENGINE.md) · [Svenska](../sv/ENGINE.md) · [ไทย](../th/ENGINE.md) · [Türkçe](../tr/ENGINE.md) · [Українська](../uk/ENGINE.md) · [Tiếng Việt](../vi/ENGINE.md) · [中文](../zh/ENGINE.md)

---

# Engine VDLU (`update.sh`)

Client di aggiornamento flashless e incrementale per moduli KSU/Magisk. Implementa il
ciclo `DIFF -> FETCH -> APPLY -> COMMIT` come una transazione riprendibile. Si conforma a `INTERFACES.md` (la legge
di convergenza).

sh POSIX puro (mksh/busybox/toybox). **SNELLO:** dipende solo da toybox (`sha256sum`/`gzip`/`base64`/`date`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c`) +
l'`ed25519-mini` incorporato (verify ed25519, **niente openssl sul dispositivo**) + un `curl` statico **recuperato** al
primo aggiornamento https (la WebUI fa il `fetch()`, lo persiste in Tier-2, e `install-tool` ne verifica la
firma+hash PRIMA di usarlo). `file://` non ha bisogno di curl. Zero dipendenza da `jq`.

## Invocazione

```sh
VDLU_DIR=/data/adb/<mod>/vdlu MODULE_DIR=/data/adb/modules/<mod> MODID=<mod> \
  sh $MODULE_DIR/vdlu/update.sh <cmd>
```

`rc 0` = ok, `rc != 0` = errore (motivo su stderr). `vdlu-verify` è fornito da un altro componente
(firma in `INTERFACES.md §6`), l'engine si limita a chiamarlo.

| cmd | fa |
|---|---|
| `check` | DIFF in sola lettura, stampa `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, non cambia nulla |
| `run` | ciclo LIVE completo + mette in stage i REBOOT-hard, rispetta `cancel`, progresso in `journal.json` |
| `resume` | riprende la transazione in sospeso (`target.json`) dalla fase corrente, idempotente, **non** fa lo swap del `.so` |
| `boot` | modalità pre-zygote: resume **+** fa lo swap dei `staged/*.vdlu-new` -> chiude `PENDING_REBOOT`->`DONE`. Senza una transazione in sospeso, esegue un ciclo fresco e applica tutto (incluso il `.so`) in un singolo boot |
| `status` | stampa `journal.json` (oppure `{"state":"idle"}`) |
| `cancel` | crea `$VDLU_DIR/cancel`, un `run` in corso si ferma al prossimo punto sicuro |

## Macchina a stati (journal.json)

```
DIFFING -> PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

`DONE` solo quando un re-hash di TUTTO combacia. Se un qualsiasi REBOOT-hard è stato messo in stage ⇒ `PENDING_REBOOT` (mai un
falso `DONE`). `ERROR` su qualsiasi fallimento, senza corrompere il modulo (i file LIVE applicati vengono ripristinati
da `rollback/<v>/`, niente di "mezzo-applicato che mente a riguardo"). La fase `fetch` ha anche un'uscita benigna, **`DEFERRED`**:
il download è stato rinviato da `net_policy` (rete non consentita), plan/target persistono e riprende al prossimo
check/boot (la WebUI mostra un toast info blu "in attesa della rete X", non un errore). Anche uno `.zip` del modulo in attesa
del riavvio, o un modulo occupato, termina in `DEFERRED`.

## Garanzie di rigore

- **FETCH:** regolato da `net_policy` (any/wifi/mobile, solo http/https, `file://` mai). Una rete non consentita ⇒
  `DEFERRED` (riprendibile), senza spendere dati. Scarica solo ciò che manca in `<sha>.part` (curl con
  `--connect-timeout` + `--speed-time`, non si blocca mai), decomprime `gz` (toybox `gunzip`), controlla `sha256sum` ==
  manifest, `mv` atomico in `blobs/<sha>`. Un blob in cache+ok viene saltato. Può seminare il blob da un file
  locale invariato (dedup/offline). **3 fallimenti sullo stesso blob = la fase aborta senza applicare nulla.** Diventa
  `FETCHED` solo quando TUTTI i blob del piano sono presenti+verificati. Al setup della toolchain registra la trust
  TLS risolta (path della CA + leggibilità, dimensione del bundle e numero di certificati) così un curl `rc 77`
  all'avvio è autoesplicativo in `boot.log`, distingue uno store vuoto da uno illeggibile (il caso del
  contesto-SELinux all'avvio).
- **APPLY** (solo da `FETCHED`): `live`/`soft` -> backup in `rollback/<v>/` -> `.vdlu-tmp` -> `chmod` -> verify ->
  `rename` atomico. `reboot` -> materializza in `staged/<path>.vdlu-new` (NON tocca l'inode vivo).
  `delete[]` -> backup -> rimuove (file e link, mai una directory). Idempotente (un file già all'hash di destinazione viene
  saltato, solo il suo modo viene impostato quando la versione lo ha cambiato). Un fallimento annulla ciò che è stato applicato,
  ogni file con copia e rename.
- **COMMIT:** re-hash di ogni `live`/`soft`, solo allora scrive `current.json`. Con file in stage ⇒
  `PENDING_REBOOT`. `boot` fa `mv -f staged/....vdlu-new $MODULE_DIR/<path>` (pre-zygote) + ri-verifica +
  `DONE`.
- **cancel:** controllato tra i file (punto sicuro), rimuove il `.vdlu-tmp`/`.part` in volo, elimina `cancel`,
  lascia il journal riprendibile (`cancelled:true`, `error:null`).
- **lock-mkdir `$VDLU_DIR/lock.d`** serializza (flock non praticabile su toybox, recupero da stale per PID). Il
  boot-retry PAZIENTE non trattiene il lock durante l'attesa (`acquire_lock_try`+release tra i tentativi) né un
  wakelock, quindi battery-safe. Un crash/rete/reboot a metà -> `resume`/`boot` prosegue.
- `boot` viene avviato da post-fs-data, pre-zygote. Quando ci sono file in stage l'hook lo attende, fino a 6 s, così lo swap
  del `.so` avviene prima che un processo lo mappi. Senza nulla in stage gira in background. Il boot-retry paziente entra in
  gioco solo con una sorgente non file (http) E `boot_retry_minutes>0`, e gira in background.
- **profile=hardened** ⇒ `vdlu-verify` obbligatorio sul manifest PRIMA dell'uso, fallimento = abort, downgrade bloccato
  (versione monotona). **trusted** ⇒ il verify è best-effort, ma l'hash di ogni blob viene SEMPRE controllato.
  Il downgrade è bloccato anche qui: per tornare indietro, installa lo `.zip` precedente.
- **Allowlist della chiave di module-update (entrambi i profiles):** `verify_manifest` rifiuta, fail-closed, qualsiasi manifest il cui `key_id` non sia nell'allowlist `key_id` configurata (vedi INTERFACES §5/§6) PRIMA che la pubkey venga selezionata, così una chiave a fiducia inferiore che risiede soltanto nel keyring (es. una chiave di fingerprint-feed) non può mai firmare un aggiornamento root flashless. Sicuro di default quando non impostato: keyring a chiave singola = solo quella chiave, keyring multichiave = rifiutato finché `key_id` non è fissato.
- **Esclusione dell'ancora di fiducia (VDLU#2):** l'engine IGNORA ogni path `vdlu/` in un piano recuperato (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`, config). Non vengono mai recuperati, applicati o eliminati, anche se un feed firmato li porta. Un feed non può mai scambiare il verificatore on-device o la chiave di firma, l'ancora di fiducia cambia solo tramite un re-flash firmato completo, così una singola chiave di firma trapelata non può persistere root via rete.
- **Busy-defer (opt-in `apply_busy_file`):** con `apply_busy_file` impostato (un path assoluto che il modulo host tocca durante le proprie operazioni, es. un backup in corso), l'APPLY è rinviato finché quel path esiste, così un aggiornamento non scambia mai i file del modulo a metà operazione. I blob sono già recuperati, così il prossimo trigger applica senza ri-download.
- **Uno `.zip` in attesa del riavvio:** il manager tiene uno `.zip` installato in `modules_update/<id>` e lo mette al posto del modulo al prossimo boot, senza confrontare le versioni. `run` lo guarda per primo. Identico al modulo vivo (l'installer lo ha attivato subito) ⇒ viene rimosso, altrimenti annullerebbe l'aggiornamento. Diverso ⇒ `DEFERRED`, e l'aggiornamento prosegue dopo il riavvio.
- **Ritorno a uno `.zip` più vecchio:** un file assente, invariato rispetto a `current.json` e non elencato in `vdlu/baseline.json` è arrivato via feed ed è andato perso con il flash, quindi viene recuperato di nuovo. Uno che la baseline elenca è stato rimosso dall'installer e resta fuori.
- **Installazioni ridotte (lite):** `vdlu/omit` elenca ciò che questo `.zip` lascia fuori, vedi INTERFACES §3.
- **Soglie di dimensione:** 128 MiB per file (`MAX_FILE_BYTES`) e 2 MiB per manifest (`MAX_MANIFEST_BYTES`), imposte prima della lettura sia in `update.sh` che in `vdlu-verify` (anti decompression-bomb / anti-OOM).
- Degrada con eleganza: binario mancante / rete giù / disco pieno -> un errore chiaro su stderr + `state:ERROR` nel
  journal, senza corrompere il modulo.

## Parsing JSON senza jq

Un flattener stile gron in `awk` (POSIX puro: `substr`/`index`/`gsub`/`split`/`printf` + locali passate come
parametri) tokenizza il manifest carattere per carattere ed emette una riga `path<TAB>value` per ogni foglia scalare
(`files/0/sha256<TAB>ab..`, `version<TAB>6`, `delete/0<TAB>etc/x`). Robusto contro JSON compatto O pretty-printed.
Lo `sh` lo consuma con `grep`/`cut`, il piano per-file viene riassemblato in un 2° `awk` in TSV
(`class st mode enc sha size path`), che diventa `$VDLU_DIR/plan.tsv`.

## File di stato (in `$VDLU_DIR`, Tier-2)

| file | ruolo |
|---|---|
| `config` | key=value (`source`/`profile`/`channel`/`net_policy`/`key_id`/`apply_busy_file`/`boot_retry_*`/…, vedi INTERFACES §5) |
| `current.json` | manifest della versione ATTIVA (base del diff), assente = mai aggiornato |
| `target.json` | manifest fissato della transazione in volo (presenza = transazione attiva), diventa `current.json` su `DONE` |
| `plan.tsv` / `plan.del` | piano + progresso per-file (st) / path da eliminare |
| `journal.json` | progresso per la WebUI (rigenerato ad ogni transizione) |
| `blobs/<sha256>` | cache del contenuto originale verificato, svuotata quando la transazione è `DONE` |
| `rollback/<version>/<path>` | backup dei file sovrascritti (undo, tiene gli ultimi 3) |
| `staged/<path>.vdlu-new` | REBOOT-hard in attesa dello swap all'avvio |
| `lock.d/` | lock-mkdir (flock non praticabile su toybox, recupero da stale per PID) |
| `prop.kept` | a quale `module.prop` pubblicato corrisponde quello installato, quando `vdlu/omit` ne mantiene l'`updateJson` |
| `tools/<abi>/curl` | curl statico recuperato (bootstrap snello), persiste tra gli aggiornamenti |
| `cancel` | richiesta di annullamento |

<!-- doc-footer -->

---

> _Questa documentazione è stata generata con Claude (Anthropic) ed è gestita da VD171. Correzioni e miglioramenti sono benvenuti, vedi [CONTRIBUTING.md](CONTRIBUTING.md)._
