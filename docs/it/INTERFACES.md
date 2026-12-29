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

> **Languages:** [English](../INTERFACES.md) · [العربية](../ar/INTERFACES.md) · [Čeština](../cs/INTERFACES.md) · [Deutsch](../de/INTERFACES.md) · [Español](../es/INTERFACES.md) · [فارسی](../fa/INTERFACES.md) · [Français](../fr/INTERFACES.md) · [हिन्दी](../hi/INTERFACES.md) · [Bahasa Indonesia](../id/INTERFACES.md) · Italiano · [日本語](../ja/INTERFACES.md) · [한국어](../ko/INTERFACES.md) · [Nederlands](../nl/INTERFACES.md) · [Polski](../pl/INTERFACES.md) · [Português](../pt/INTERFACES.md) · [Русский](../ru/INTERFACES.md) · [Svenska](../sv/INTERFACES.md) · [ไทย](../th/INTERFACES.md) · [Türkçe](../tr/INTERFACES.md) · [Українська](../uk/INTERFACES.md) · [Tiếng Việt](../vi/INTERFACES.md) · [中文](../zh/INTERFACES.md)

---

# VDLU: Contratto di interfaccia (la giunzione tra i componenti)

**Legge di convergenza:** ogni componente si conforma a questo file. I pezzi devono **combaciare**. Le
firme CLI, i nomi dei file e le chiavi JSON qui sotto sono **immutabili** (una modifica significa prima allinearsi qui).

Principi ereditati dai repo: **sh POSIX puro** sul dispositivo (niente bashism, gira con toybox/busybox +
`sha256sum`/`gzip`/`base64`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c` di toybox + il `curl` recuperato + l'`ed25519-mini` incorporato, snello, senza bundle di
binari), **zero commenti gratuiti**, **sempre release**, **rigore sul fallimento** (transazione riprendibile, niente di
falsamente "concluso", niente di perso), **niente allentato**.

---

## 1. Layout dello stato (Tier-2, fuori dalla directory del modulo)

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
`cancelled:true` nel journal = l'engine si è fermato su un annullamento (uno stato non terminale, riprendibile, `error`
resta null).

Engine vendorizzato nel modulo: `$MODULE_DIR/vdlu/update.sh` (+ `vdlu-verify`). `$MODULE_DIR =
/data/adb/modules/<module>`. L'engine riceve tramite env: `VDLU_DIR`, `MODULE_DIR`, `MODID`.

## 2. CLI dell'engine (componente ENGINE)

`sh update.sh <cmd>` restituisce rc 0 = ok, !=0 = errore (lo stderr contiene il motivo). `check` restituisce sempre 0, e un controllo che non si è potuto fare stampa `{"ok":false,"error":"busy|offline|check_failed"}`:

| cmd | fa |
|---|---|
| `check` | DIFF: scarica il manifest, confronta, stampa un JSON su 1 riga `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, non cambia nulla. Dispositivo PIÙ AVANTI del feed (downgrade bloccato) = uno stato BENIGNO: `{"update":false,"ahead":true,"from":N,"to":M}` + rc0 (mai "check failed"). rc di do_diff: 2 fetch/parse, 3 verify/meta, 4 ahead, 5 stessa versione, 6 piano non scritto, 7 versione installata illeggibile |
| `run` | ciclo completo: DIFF->FETCH->APPLY->COMMIT, rispetta `cancel`, scrive il progresso su `journal.json`, applica LIVE, mette in stage i REBOOT-hard |
| `resume` | riprende la transazione di `journal.json` dalla fase corrente (idempotente) |
| `boot` | modalità pre-zygote: `resume` + esegue lo SWAP dei `staged/*.vdlu-new` (applica il `.so`), chiude `PENDING_REBOOT`->`DONE` |
| `status` | stampa `journal.json` (oppure `{"state":"idle"}`) |
| `cancel` | crea `$VDLU_DIR/cancel` (un `run` in corso si ferma al prossimo punto sicuro) |

Sorgente del blob/manifest: `source` dalla config. `<source>` + `/manifest.json`, `/blobs/<sha>`, `/blobs/<sha>.gz`.
`source` inizia con `https://` (curl statico recuperato, TLS) oppure `file://` (staging locale).

## 3. manifest.json (prodotto dal PRODUCER, consumato dall'ENGINE)

```json
{ "schema":1, "module":"<id>", "version":<int>, "version_name":"<str>", "built":"<ISO8601>",
  "engine_min":5, "key_id":"<str>", "channel":"stable",
  "files":[ {"path":"webroot/index.html","sha256":"<hex64>","size":<int>,"mode":"0644","enc":"raw|gz","class":"live|soft|reboot"} ],
  "delete":["<path>"], "sig":"<base64>" }
```

- `files[]` = l'albero di destinazione COMPLETO. `class`: `live` (webroot/bin/lib/confs/script-on-demand/module.prop) ·
  `soft` (service.sh/post-fs-data.sh/boot-completed.sh) · `reboot` (`zygisk/**/*.so`, `system/**`, `*.rule`).
  Default per path, non fa mai il downgrade `reboot`->`live`.
- `enc`: `gz` (gzip `-9 -n`, deterministico, gunzip di toybox sul dispositivo) solo quando comprime bene E la
  dimensione è significativa, `sha256` è SEMPRE del contenuto originale.
- `sig`: firma del manifest canonico SENZA il campo `sig` (§6).
- **Esclusione dell'ancora di fiducia (lato-engine, VDLU#2):** l'engine SCARTA dal piano ogni path `files[]`/`delete[]` sotto `vdlu/` (i propri `update.sh`/`vdlu-verify`/`verify/*`/`keyring/*`/config), mai recuperato, applicato o eliminato, anche se un feed firmato li porta. L'ancora di fiducia on-device cambia solo tramite un re-flash firmato completo, non via rete, anche `vdlu-pack` esclude `vdlu/` lato-producer, quindi questo è un secondo guard, lato-engine, contro una chiave di firma trapelata.
- **Riduzione del piano per ABI (lato-engine, VDLU#3):** il feed è impacchettato dallo zip universal-full (tutte e 4 le ABI, `arm64-v8a`/`armeabi-v7a`/`x86`/`x86_64`), ma `customize.sh` sfoltisce ogni installazione fino all'UNICA ABI in uso sul dispositivo. L'engine rileva quell'unica ABI on-device (quella di cui esiste `bin/<abi>`, `vdlu/verify/<abi>`, `verify/<abi>`, `lib/<abi>` o `zygisk/<abi>.so` sotto `MODULE_DIR`, altrimenti `getprop ro.product.cpu.abi`) e SCARTA dal piano ogni path con un segmento di ABI nota che NON è quella del dispositivo, così un'installazione ridotta a una sola ABI non viene riportata verso l'albero universal-full (~255 MiB). ⛔ **HARD: è soltanto una RIDUZIONE del piano (non aggiunge né altera mai un path) e viene eseguita DOPO `validate_plan`, quindi i controlli di sicurezza vedono sempre il manifest COMPLETO**. Non può nascondere un aggiornamento malevolo dei file dell'ABI del dispositivo né di quelli senza ABI. **Fail-SAFE:** se l'ABI non è rilevabile non scarta nulla (si comporta come prima). Il feed resta impacchettato come universal-full (nessuna modifica a `vdlu-pack`).
  Una seconda ABI che il dispositivo esegue (`ro.product.cpu.abilist`) resta nel piano solo sotto `zygisk/`, da dove il sistema carica la libreria in ogni app, quindi viene aggiornata anche la libreria Zygisk a 32 bit accanto a quella a 64 bit.

**`.zip` ridotti (lite) e per-ABI (`vdlu/omit`).** Il feed è impacchettato dall'albero completo. Uno `.zip` che lascia fuori
dei file di proposito include `vdlu/omit`, un path o pattern di shell per riga (`#` inizia un commento). Un aggiornamento via
feed salta i file elencati che non sono sul dispositivo, aggiorna quelli che ci sono e mantiene l'`updateJson` installato in
`module.prop`. Una lista vuota, o con soli commenti, mantiene solo l'`updateJson`. Come tutto ciò che sta sotto `vdlu/`,
cambia solo con un flash, e `vdlu-pack` non lo mette mai nel feed.

## 4. journal.json (l'ENGINE scrive, la WEBUI legge, il contratto di progresso)

```json
{ "schema":1, "module":"<id>", "target":<version>, "from":<version>,
  "phase":"diff|fetch|apply|commit", "state":"DIFFING|PLANNED|FETCHING|FETCHED|APPLYING|APPLIED_LIVE|PENDING_REBOOT|DONE|ERROR|DEFERRED",
  "total":<int>, "done":<int>, "current":"<path>", "bytes":<int>, "reboot_pending":bool,
  "cancelled":bool, "error":"<str|null>", "updated":"<ISO8601>",
  "items":[ {"path":"<p>","sha256":"<h>","class":"<c>","st":"pending|fetched|applied|staged|skipped"} ] }
```

Macchina a stati (ordine fisso): `DIFFING→PLANNED→FETCHING→FETCHED→APPLYING→APPLIED_LIVE→(PENDING_REBOOT|DONE)`.
`DONE` solo quando un re-hash di TUTTO combacia. Un REBOOT-hard messo in stage ⇒ `PENDING_REBOOT` (non `DONE`). Uscite
dalla fase `fetch`: `ERROR` (fallimento hard) oppure `DEFERRED` (net_policy ha bloccato il download, benigno/riprendibile,
non un errore). `DEFERRED` chiude anche un run il cui modulo è occupato (`current` = `module busy`) o ha uno `.zip` in attesa
del riavvio (`current` = `zip waiting for the reboot`).

Ogni `run`/`resume` termina in uno stato finale, anche se si ferma al diff: `ERROR` (`error` è `offline` o il motivo), oppure `DONE` con `phase:"diff"` quando non c'era nulla da applicare. Un modulo occupato (`apply_busy_file`) termina in `DEFERRED`.

## 5. config (key=value, una per riga, modificabile nella WEBUI)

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

**Boot retry (offline), PAZIENTE, battery-safe:** solo al `boot` (mai su check/auto-open). Se il fetch del manifest
fallisce per RETE (`fetch_offline` classifica in base all'exit del fetcher), attende e riprova fino al
successo OPPURE all'esaurimento di `boot_retry_minutes` di tempo AWAKE. Un design che **non trattiene nulla e non scarica**:
- **Zero wakelock:** tra i tentativi c'è `sleep`, che si congela in deep-sleep -> il dispositivo dorme normalmente
  (~zero batteria), il retry si mette in pausa e riprende una volta che il dispositivo è già sveglio.
- **Zero lock trattenuto:** `acquire_lock_try`+release TRA i tentativi (non trattiene il lock durante l'attesa) ->
  `run`/check manuale non bloccano mai, se un run manuale mette in stage un TARGET nel frattempo, il boot rinvia.
- **Non sveglia la radio per niente:** un probe `net_allowed` (tramite `net_type`/`ip route get`, un lookup di route del
  kernel che rispetta il policy-routing di Android, nessun pacchetto) regola ogni tentativo, spende un fetch solo una volta
  che la rete è comparsa.
- NON riprova mai un fallimento deterministico (manifest/sig/downgrade). `--connect-timeout 15` sul fetch (non si
  blocca su un captive portal). `boot` completa lo swap del `.so` prima di zygote (l'hook lo attende fino a 6 s), quindi con
  `boot_retry_minutes>0`, una sorgente http e nessuna rete, l'engine continua a provare in background fino a quel tempo, e
  l'avvio del dispositivo non lo attende.
- ⛔ **HARD: attivare `boot_retry_minutes>0` richiede l'engine PAZIENTE** (quello con
  `net_allowed`+`acquire_lock_try`). Il PRECEDENTE boot-retry (trattiene il lock per tutta la
  finestra + riprova alla cieca curl offline) **SCARICA la batteria/sveglia la radio**. Attivare il retry su un vecchio
  engine è un autogol. Quando lo si abilita, vendorizza l'engine corrente.

**`net_policy` (any|wifi|mobile):** regola il **DOWNLOAD** per tipo di rete. `net_type()` classifica l'egress
di `ip route get` (iface cellulare `rmnet`/`ccmni` = mobile, tutto il resto = wifi, e un clat `v4-<iface>` conta come la sua iface di base, lookup del kernel, nessun
pacchetto). `net_allowed()` confronta con `net_policy` e regola `do_fetch` (blob) + il probe del boot-retry
paziente. Il **check del manifest resta libero** (minuscolo -> la UI segnala un aggiornamento su qualsiasi rete), solo il download
attende la rete consentita. Un download su una rete non consentita = lo stato **`DEFERRED`** nel journal
(NON ERROR, un gentile toast INFO blu "in attesa della rete X", plan/target persistono, riprende al prossimo
check/boot sulla rete giusta). `net_policy` **sostituisce** `allow_metered` (che non è mai stato consumato).
(`file://` non è mai regolato).

## 6. Firma (il PRODUCER firma sul PC via openssl, l'ENGINE verifica sul dispositivo via ed25519-mini)

- Canonicalizzazione: il manifest SENZA `sig`, chiavi ordinate, JSON compatto (nessuno spazio superfluo), UTF-8.
  Ciò che viene firmato/verificato = l'esadecimale `sha256` di quella forma canonica (da determinismo cross-tool).
- `producer/vdlu-sign <manifest.json> <privkey.pem> <key_id>` -> inietta `key_id` + `sig` (base64 della firma ed25519 dello sha256 canonico) nel manifest, in place.
- `engine/vdlu-verify <manifest.json> <keyring_dir>` -> rc 0 se la `sig` corrisponde alla pubkey `<key_id>.pub` nel
  keyring (SNELLO: pubkey **RAW 32 byte**). Internamente, nessun openssl: `sha256sum`/`base64 -d` di toybox + il
  binario `ed25519-mini` incorporato (CLI `ed25519-mini <pub32> <msg> <sig64>`, rc 0=valida/1=non valida/2=uso).
  rc!=0 = rifiuto. **`profile=hardened` ⇒ verify obbligatorio, fallimento = abort.**
  `profile=trusted` ⇒ il verify è best-effort (fonte già fidata via SSH), ma l'hash di ogni blob viene SEMPRE controllato.
- **Allowlist della chiave di module-update (fail-closed, prima della selezione della pubkey):** il `key_id` del manifest deve essere una chiave MODULE-UPDATE accettata prima che `<key_id>.pub` venga selezionata. Il `key_id` della config (§5) è quella allowlist. Un keyring può portare ANCHE una chiave a fiducia inferiore (es. una chiave di fingerprint-feed, automatizzata, account diverso), senza l'allowlist un manifest firmato da quella chiave verrebbe verificato e applicherebbe un intero aggiornamento root flashless in caso di leak. `verify_manifest` lo impone in ENTRAMBI i profiles e passa l'insieme risolto a `vdlu-verify` tramite l'env `VDLU_KEYID_ALLOW` (così il verificatore standalone concorda). Non impostato è sicuro di default (keyring a chiave singola: solo quella chiave, keyring multichiave: rifiutato finché `key_id` non è fissato). La radice di fiducia del fingerprint-feed è un percorso SEPARATO, con la propria chiave fissata, e non è influenzata.
- `producer/vdlu-keygen <id> <out>` -> genera `<id>.pem` (priv) + `<id>.pub` (PEM, per il tooling sul PC) +
  `<id>.pub.raw` (**RAW 32B** = la `<id>.pub` del keyring snello sul dispositivo). openssl `genpkey -algorithm ed25519`.

## 7. Verifica del blob (ENGINE)

Scarica `<source>/blobs/<sha>` (o `.gz` se `enc=gz`), scrive `.part`, se `gz` decomprime (`gunzip`),
controlla `sha256sum` == lo `sha256` del manifest, corrisponde -> `mv` atomico in `$VDLU_DIR/blobs/<sha>`. 3 fallimenti sullo
stesso blob = aborta la fase (niente applicato). Un blob già in `$VDLU_DIR/blobs/<sha>` con hash ok =
salta il download.

## 8. APPLY per classe (ENGINE)

- `live`/`soft`: backup `rollback/<v>/<path>` -> scrive `$MODULE_DIR/<path>.vdlu-tmp` dal blob -> `chmod mode` ->
  `rename` atomico sulla destinazione. Già all'hash di destinazione = salta. (Nella variante Zygisk la scrittura va alla
  directory montata = merge per-file, mai `rm -rf` della directory.)
- `reboot`: materializza in `$VDLU_DIR/staged/<path>.vdlu-new` (NON tocca quello vivo). Lo swap è al `boot`.
- `delete[]`: backup -> rimuove. Solo file e link: una directory viene mantenuta, può contenere file dell'utente.

## 9. WEBUI ↔ ENGINE (componente WEBUI)

- Lancia: `ksu.exec("sh $MODULE_DIR/vdlu/update.sh run")` (background).
- Progresso: un poll leggero `ksu.exec("cat $VDLU_DIR/journal.json")` ogni ~1s, renderizza `{phase,state,total,done,current,bytes}`.
- Liveness: journal assente per 8 tick ⇒ "nessuna risposta". Journal CONGELATO (stessi valori) per 20 tick (5 tick durante `DIFFING`) ⇒ controlla `lock.d` e il suo pid: vivo = prosegue (fetch lento di 1 blob), morto = errore + Resume. Senza questo, un run morto a metà fetch congelerebbe il toast su "updating". Un journal lasciato da un run PRECEDENTE non è una risposta a uno nuovo: il comando di lancio lo restituisce, e il poll lo ignora finché non cambia o finché l'engine non è più in esecuzione.
- Cancel: `ksu.exec("touch $VDLU_DIR/cancel")`. Il comando di lancio rimuove prima un'eventuale richiesta rimasta, e l'engine la cancella al termine della transazione.
- Config: legge/scrive `$VDLU_DIR/config` (key=value) in una scheda "Updates". Una scrittura alla volta, ognuna su una lettura appena fatta e resa effettiva con un rename, e mai quando quella lettura è fallita. I commenti e le chiavi sconosciute vengono conservati.
- Toast: barra + `phase done/total · current`, al termine con `reboot_pending` ⇒ un banner persistente "riavvia per attivare il .so".
- Barra di aggiornamento (banner di riavvio): si chiude con la "x", e la chiusura viene salvata lato WebUI (localStorage, per modulo, con la versione di destinazione come chiave), quindi sopravvive a un riavvio della WebUI. Una versione SUCCESSIVA mostra di nuovo la barra. Il toggle di configurazione `silent_update` (pannello Updates) sopprime del tutto la barra, ma l'aggiornamento viene comunque applicato.
- Auto-open (`auto_on_webui_open=1`): esegue prima un `check()` SILENZIOSO (nessun toast di progresso), lancia il `run`+toast persistente solo se `update && fetch>0`. Aggiornato/ahead/niente-di-nuovo = un risultato inline nel pannello, zero toast residuo. Non intrusivo come il pulsante manuale (il toast compare solo quando c'è un download reale). Il bootstrap del curl è una tantum.

## 10. Adozione in un modulo host (ADOPTION): i collegamenti che l'adottante applica

Vendorizzare VDLU in un modulo significa applicare una serie di snippet da copiare e incollare, non un componente in esecuzione.
[`docs/QUICKSTART.md`](QUICKSTART.md) è la checklist passo per passo, e copre:
- l'hook `auto_on_reboot` in `post-fs-data`/`service.sh` (pre-zygote → `update.sh boot`) e `auto_on_webui_open`.
- i default del `config` + il keyring incorporato + la vendorizzazione (`<module>/vdlu/`).
- il collegamento del pannello nella WebUI e i passaggi lato release: `vdlu-pack` + `vdlu-sign` + `baseline.json`.

## 11. Toolchain recuperata + baseline (SNELLO, Approccio B)

**Layout nel modulo (zip):** `vdlu/{update.sh, vdlu-verify, config.default, keyring/<id>.pub (RAW 32B),
verify/<abi>/ed25519-mini, baseline.json}`. **NESSUN** `bin/` (openssl/curl/zstd). `customize.sh` può potare
`verify/` fino all'ABI del dispositivo (`vdlu-verify` trova il mini in `<dir>/ed25519-mini` OPPURE `<dir>/verify/<abi>/ed25519-mini`).

**ed25519-mini** (binario incorporato, solo-verify): `ed25519-mini <pubkey32> <msg> <sig64>` -> rc 0=valida,
1=non valida, 2=uso/IO. msg = i byte firmati esatti (NON ri-hasha). TweetNaCl PD, un binario per ABI linkato solo a bionic, PROVENANCE.

**tools-feed** (solo profilo pubblico/https): servito a `<tools_source>` (default derivato: scambia l'ultimo segmento
di `source` con `vdlu-tools`, es. `https://<user>.github.io/<repo>/vdlu-tools`). Contiene:
- `tools-manifest.json`: un manifest `vdlu-pack` FIRMATO sull'albero `<abi>/curl`, che fissa lo `sha256` di
  ogni curl (stessa chiave `release-2026`).
- `<abi>/curl`: il curl **statico** GREZZO (autonomo, ~1.5MB, curl 8.24.0 + mbedTLS, API 26). 🪤 mbedTLS NON
  porta con sé un CA bundle: `fetch_url` passa `--capath` (auto-rilevamento del trust store di Android: `/system/etc/security/cacerts`
  -> conscrypt APEX, `ca_path` sovrascrive). Nessun capath = errore 60. L'integrità è l'ed25519, il cert-check è difesa in profondità.

**install-tool** (ENGINE): `update.sh install-tool <abi>` legge `$VDLU_DIR/.work/{tools-manifest.json, tool.<abi>}`
(la WEBUI lo scarica via `fetch()` e lo scrive li), **verifica la firma del tools-manifest (ed25519-mini,
OBBLIGATORIA in qualsiasi profilo)** + l'hash del curl == manifest + che giri su questo dispositivo, e solo allora lo installa in `$VDLU_DIR/tools/<abi>/curl` (0755).
Il curl gira come root -> sig+hash prima dell'exec chiude l'RCE. Persiste in Tier-2: mai ri-scaricato (tranne alla disinstallazione).

**fetch-bootstrap** (WEBUI, `ensureToolchain()`): gira prima di check/run/resume. `file://` = no-op, curl GIÀ
disponibile (Tier-2, OPPURE `module/bin/<abi>/curl` da un modulo **self-bundled**, OPPURE di sistema) = no-op
(VDLU riusa il curl esistente), solo `https` **senza alcun curl** scarica curl + tools-manifest via la webview, li scrive
in `.work` (base64 a chunk via `ksu.exec`), chiama `install-tool`. La fiducia = il controllo on-device, non il download.

> 🪤 **Snello (fetch-bootstrap) ≠ obbligatorio.** Un modulo il cui `bin/` esiste per le SUE PROPRIE feature (es. imbarca
> restic/rclone/age/tar/curl...) **non** si snellisce a ~2MB né scarica curl. VDLU adotta l'engine snello
> (gz, mini, baseline, fix) e **riusa** la toolchain incorporata. Solo i moduli senza una propria toolchain
> guadagnano i ~2MB.

**baseline.json** (fix da:0): la release copia il `manifest.json` NON FIRMATO della versione spedita in
`vdlu/baseline.json` (arriva dentro lo `.zip` flashato, quindi non serve alcuna chiave), a un'installazione pulita l'engine semina `current.json` da esso (`init_paths`, solo se assente) -> il
dispositivo nasce "corrente", senza auto-aggiornamento di sé stesso e senza re-fetch.

<!-- doc-footer -->

---

> _Questa documentazione è stata generata con Claude (Anthropic) ed è gestita da VD171. Correzioni e miglioramenti sono benvenuti, vedi [CONTRIBUTING.md](CONTRIBUTING.md)._
