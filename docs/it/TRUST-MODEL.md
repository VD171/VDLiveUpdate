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

> **Languages:** [English](../TRUST-MODEL.md) · [العربية](../ar/TRUST-MODEL.md) · [Čeština](../cs/TRUST-MODEL.md) · [Deutsch](../de/TRUST-MODEL.md) · [Español](../es/TRUST-MODEL.md) · [فارسی](../fa/TRUST-MODEL.md) · [Français](../fr/TRUST-MODEL.md) · [हिन्दी](../hi/TRUST-MODEL.md) · [Bahasa Indonesia](../id/TRUST-MODEL.md) · Italiano · [日本語](../ja/TRUST-MODEL.md) · [한국어](../ko/TRUST-MODEL.md) · [Nederlands](../nl/TRUST-MODEL.md) · [Polski](../pl/TRUST-MODEL.md) · [Português](../pt/TRUST-MODEL.md) · [Русский](../ru/TRUST-MODEL.md) · [Svenska](../sv/TRUST-MODEL.md) · [ไทย](../th/TRUST-MODEL.md) · [Türkçe](../tr/TRUST-MODEL.md) · [Українська](../uk/TRUST-MODEL.md) · [Tiếng Việt](../vi/TRUST-MODEL.md) · [中文](../zh/TRUST-MODEL.md)

---

# Policy di sicurezza e modello di fiducia

VDLiveUpdate (VDLU) applica **aggiornamenti root flashless** a un modulo vivo: scrive
in `/data/adb/modules/<mod>` e fa lo swap di una `.so` Zygisk all'avvio. Ogni campo di
un manifest recuperato (`path`, `sha256`, `delete[]`, `mode`, ...) è **input ostile**. Un
feed avvelenato o un MITM lo consegna. Questa pagina è il modello di fiducia e la policy
di responsible disclosure. Per il contratto di giunzione completo vedi
[`INTERFACES.md`](INTERFACES.md), e gli interni di engine/producer in
[`ENGINE.md`](ENGINE.md) e [`PRODUCER.md`](PRODUCER.md), la pagina wiki
**Security-and-Trust-Model** porta lo stesso modello per i lettori fuori dal repo.

## Versioni supportate

Le correzioni di sicurezza arrivano nell'ultima `ENGINE_VERSION`, un manifest firmato
dichiara l'engine minimo di cui ha bisogno tramite `engine_min`, e l'engine on-device
rifiuta un manifest che chiede più di quanto implementa. Gli engine vendorizzati più
vecchi devono fare **re-vendor** per ottenere una correzione, non essere back-patchati
in place.

| ENGINE_VERSION | stato |
|---|---|
| 16 (corrente) | supportato: un dispositivo senza `curl` scarica con il `wget` di busybox, e senza rete lo segnala |
| 15 | superato: senza spazio per le copie di backup non viene sostituito nulla, un rollback rimuove solo ciò che l'aggiornamento stesso ha creato, e uno `.zip` ancora in estrazione non viene toccato |
| 14 | superato: un file portato da una versione più recente viene installato di nuovo dopo il ritorno a uno `.zip` più vecchio, uno `.zip` in attesa del riavvio viene rispettato e uno già attivo non può annullare un aggiornamento, un disco pieno o un'interruzione di corrente non può né perdere un aggiornamento in sospeso né lasciare un file troncato, `delete[]` non rimuove mai una directory, e un'installazione ridotta (lite) resta lite (`vdlu/omit`) |
| 13 | superato: ogni `run`/`resume` termina in uno stato finale del journal (`ERROR` con il motivo, `DONE` o `DEFERRED`), una richiesta di annullamento scade con la propria transazione, e le protezioni da stessa versione e downgrade valgono anche senza `current.json` |
| 12 | superato: un `run` o un `boot` senza nulla da applicare non lascia più il journal in `DIFFING`, e un lock che un altro processo sta acquisendo in quel momento non viene mai scambiato per uno obsoleto |
| 11 | superato: un feed il cui `version` è uguale al `versionCode` installato non viene mai riapplicato sull'albero vivo (`validate_meta` restituisce aggiornato, per entrambi i profiles trusted e hardened), così un feed della stessa versione non può ri-hashare e sovrascrivere una modifica on-device, i release sono immutabili e fanno sempre il bump del versionCode, così un feed della stessa versione non è mai un aggiornamento in avanti legittimo |
| 10 | superato: `clear_stale_journal` ora viene eseguito anche all'inizio di run/resume (non solo al boot), così un modulo riflashato a un `versionCode` superiore non riprende un plan di downgrade obsoleto prima di un riavvio (chiude la finestra di ripristino in anticipo sul feed prima del riavvio) |
| 9 | superato: il verbo `check` restituisce sempre JSON analizzabile (`busy`/`offline`/`check_failed`, mai una risposta vuota) e limita il tempo di fetch del manifesto, così la WebUI resta reattiva durante un check concorrente |
| 8 | superato: riduzione di plan consapevole dell'ABI (scarta i paths di altre ABI così un install sfoltito per ABI smette di ri-scaricare l'albero universal-full, una riduzione pura dopo `validate_plan`, fail-safe quando l'ABI del dispositivo non è rilevabile) |
| 7 | superato: mai riportare indietro un modulo più avanti del feed (il `versionCode` installato dal vivo fa da base alla versione "from"), auto-riparazione al boot di un plan di downgrade obsoleto |
| 6 | superato: auto-riparazione al boot di un journal obsoleto con `target <= 0` (il baseline 0 lasciato da uno stub rimosso non guida più alcuna UI o azione di boot) |
| 5 | superato: esclusione dell'ancora di fiducia lato-engine (la dir `vdlu/` viene ignorata anche se un feed la porta), soglie di 128 MiB per-file / 2 MiB manifest |
| 4 | superato: allowlist `key_id`, rifiuto dei path con dot-segment/trailing-slash, size cap, lock in fase di check |
| <= 3 | non supportato: fai il re-vendor dell'engine corrente |

Qualsiasi modifica alla verifica dell'engine o alla logica di apply fa il bump di
`ENGINE_VERSION`.

## Segnalare una vulnerabilità

Segnala privatamente. **Non** aprire una issue pubblica, PR o post sul forum per un bug
di sicurezza. Usa i contatti del progetto (vedi [`CONTRIBUTING.md`](../CONTRIBUTING.md)):

- Telegram: **@VD_Priv8** (https://t.me/VD_Priv8)
- Canale: **@Priv8_VD** (https://t.me/Priv8_VD)
- E-mail: **vd.priv8@pm.me**

Includi la versione dell'engine, il `profile` in uso, e un manifest o feed che riproduce
il problema. Le correzioni vengono spedite come una nuova `ENGINE_VERSION` con una voce
nel `CHANGELOG.md`, coordina i tempi della disclosure sul thread della segnalazione.

## Modello di fiducia

- **Firme ed25519 detached.** Il producer firma il manifest canonico sul PC (openssl),
  il dispositivo verifica con l'`ed25519-mini` incorporato, **niente openssl sul
  dispositivo**. Il messaggio firmato è lo sha256 esadecimale del manifest senza il suo
  campo `sig` (chiavi ordinate, compatto, UTF-8), così sign e verify derivano gli stessi
  byte su due runtime senza una libreria JSON sul dispositivo.
- **Keyring = pubkey RAW da 32 byte**, solo-flash. Il keyring del dispositivo spedisce
  `<key_id>.pub` come la chiave grezza da 32 byte (mai il PEM), `vdlu-pack` **esclude** il
  keyring e i binari `verify/` dal feed, così un manifest non può mai riscrivere l'ancora
  di fiducia on-device via rete.
- **Esclusione dell'ancora di fiducia lato-engine (VDLU#2).** Indipendentemente
  dall'esclusione lato-producer qui sopra, l'engine on-device **ignora** ogni path `vdlu/`
  (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`, config) in un piano recuperato. Non
  li recupera, applica o elimina mai, anche se un feed li porta. Un feed pubblicato spedisce
  l'intero albero del modulo, `vdlu/` incluso, quindi l'engine scarta silenziosamente quei
  path invece di rifiutare il manifest: il modulo si aggiorna comunque, e l'ancora di
  fiducia cambia solo tramite un re-flash firmato completo. Una singola chiave di firma
  trapelata non può più scambiare il verificatore o la chiave di firma via rete e persistere
  root.
- **Allowlist `key_id` di module-update (fail-closed, prima della selezione della
  pubkey).** Un keyring può legittimamente portare più di una chiave (per esempio una
  chiave di fingerprint-feed a fiducia inferiore accanto alla chiave di release). Prima
  che `<key_id>.pub` venga mai selezionata, `verify_manifest` rifiuta qualsiasi manifest
  il cui `key_id` non sia nell'allowlist configurata, in **entrambi** i profiles, e
  replica l'insieme risolto in `vdlu-verify` tramite `VDLU_KEYID_ALLOW`. Questo chiude un
  bypass per cui una chiave a fiducia inferiore trapelata potrebbe altrimenti firmare un
  aggiornamento root flashless completo. Sicuro di default quando `key_id` non è
  impostato: un keyring a **chiave singola** si auto-fissa su quell'unica chiave, un
  keyring **multichiave** è rifiutato finché `key_id` non è fissato (separate da virgola
  per la rotazione).
- **La radice di fiducia del fingerprint-feed è un path separato e fissato** con la
  propria chiave, non è mai raggiungibile tramite il path di module-update qui sopra.
- **La baseline è un seme locale fidato.** `baseline.json` arriva dentro lo zip flashato
  (il confine di fiducia dell'installazione), quindi è non firmata e senza chiave e **non**
  passa per `vdlu-verify`, solo un manifest **recuperato** dal feed viene verificato.
  Questo tiene la chiave di firma fuori dalla CI.

## Garanzie fail-closed

- **`validate_plan` gira prima di ogni fetch o apply.** In `do_diff`, fail-closed,
  rifiuta il manifest **intero** se un qualsiasi `path` è assoluto, contiene un segmento
  `..` o `.`, finisce in `/`, o contiene un carattere di controllo, se un qualsiasi
  `sha256` non è `^[0-9a-f]{64}$`, o se un qualsiasi `mode`/`class`/`enc` è invalido.
  Nessun campo ostile raggiunge una shell, e `cmd_check` non porta alcuna interpolazione
  `system()`.
- **Contenimento del path.** Ogni scrittura ed eliminazione è confinata in `MODULE_DIR`
  tramite `contained()`: apply, delete, e lo `stage_file` del reboot passano tutti per lo
  stesso guard. I symlink nell'albero vengono saltati dal producer (non fanno mai
  trapelare contenuto da fuori).
- **Due profiles, fail-closed per inversione.** `trusted` (privato, sorgente SSH-staged)
  è l'**unico** opt-in al verify best-effort, **qualsiasi** altro valore (incluso un
  typo, uno spazio/CR finale, o un case diverso) viene trattato come `hardened`, dove una
  firma valida è **obbligatoria** e un fallimento aborta. Lo `sha256` di ogni blob viene
  controllato in entrambi i profiles.
- **Firma + hash prima di ogni exec di tool.** Il `curl` statico recuperato gira come
  root, quindi `install-tool` verifica la firma del tools-manifest (ed25519-mini,
  obbligatoria in **qualsiasi** profile) e l'hash del curl **prima** che venga installato
  ed eseguito. Sig+hash prima dell'exec chiude la RCE.
- **Transazione riprendibile e pin-safe.** Il manifest in volo è fissato in
  `target.json`, un crash, una perdita di rete, o un reboot riprende dal journal senza
  ri-decidere il piano. Il downgrade è bloccato (`version` monotona), il campo `module`
  firmato deve essere uguale a `MODID`, e `delete[]` gira solo a `finalize_done` (un
  `PENDING_REBOOT` non elimina nulla). Niente è mai "concluso" senza un re-hash completo,
  niente viene sovrascritto senza prima un backup `rollback/<v>/`.

## Hardening (difesa in profondità)

- **Size cap.** Il manifest, il tools-manifest, e il path di download senza curl
  `wget`/`head -c` sono tutti limitati prima di essere letti (anti-OOM / anti-flood). Un
  blob fallisce la sua fase dopo 3 tentativi. Le soglie sono **128 MiB per file**
  (`MAX_FILE_BYTES`) e **2 MiB per il manifest** (`MAX_MANIFEST_BYTES`), imposte in
  `update.sh` e replicate in `vdlu-verify`.
- **Lock in fase di check.** `check` prende il lock-mkdir prima di ricostruire la sua work
  dir, così un'esecuzione concorrente non può entrare in race con essa.
- **Contenimento dello staging.** `stage_file` ha lo stesso guard `contained()` delle
  primitive di apply live, così nemmeno un path reboot-hard in stage può sfuggire a
  `MODULE_DIR`.
- **Il TLS è difesa in profondità, non la radice di fiducia.** Il curl statico usa
  mbedTLS con il trust store di Android (`--capath`, override `ca_path`), la garanzia di
  integrità è la firma ed25519, il controllo del cert è un secondo livello.

## Vedi anche

- [`INTERFACES.md`](INTERFACES.md): il contratto di giunzione immutabile (§5 config, §6 firma, §11 toolchain).
- [`ENGINE.md`](ENGINE.md): l'engine device-side e la sua macchina a stati.
- [`PRODUCER.md`](PRODUCER.md): packing, firma, canonicalizzazione, e rotazione delle chiavi.
- Wiki: **Security-and-Trust-Model**.

<!-- doc-footer -->

---

> _Questa documentazione è stata generata con Claude (Anthropic) ed è gestita da VD171. Correzioni e miglioramenti sono benvenuti, vedi [CONTRIBUTING.md](CONTRIBUTING.md)._
