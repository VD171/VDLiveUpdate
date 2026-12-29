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

> **Languages:** [English](../ENGINE.md) · [العربية](../ar/ENGINE.md) · [Čeština](../cs/ENGINE.md) · [Deutsch](../de/ENGINE.md) · [Español](../es/ENGINE.md) · [فارسی](../fa/ENGINE.md) · [Français](../fr/ENGINE.md) · [हिन्दी](../hi/ENGINE.md) · [Bahasa Indonesia](../id/ENGINE.md) · [Italiano](../it/ENGINE.md) · [日本語](../ja/ENGINE.md) · [한국어](../ko/ENGINE.md) · [Nederlands](../nl/ENGINE.md) · [Polski](../pl/ENGINE.md) · [Português](../pt/ENGINE.md) · [Русский](../ru/ENGINE.md) · Svenska · [ไทย](../th/ENGINE.md) · [Türkçe](../tr/ENGINE.md) · [Українська](../uk/ENGINE.md) · [Tiếng Việt](../vi/ENGINE.md) · [中文](../zh/ENGINE.md)

---

# VDLU-motorn (`update.sh`)

Flashless, inkrementell uppdateringsklient för KSU/Magisk-moduler. Implementerar
cykeln `DIFF -> FETCH -> APPLY -> COMMIT` som en återupptagbar transaktion. Rättar sig efter `INTERFACES.md` (konvergens-
lagen).

Ren POSIX sh (mksh/busybox/toybox). **SLIM:** den beror endast på toybox (`sha256sum`/`gzip`/`base64`/`date`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c`) +
den inbäddade `ed25519-mini` (ed25519 verify, **ingen openssl på enheten**) + en statisk `curl` som **hämtas** vid
den första https-uppdateringen (WebUI gör `fetch()`, bevarar den i Tier-2, och `install-tool` verifierar dess
signatur+hash INNAN den används). `file://` behöver ingen curl. Noll beroende av `jq`.

## Anrop

```sh
VDLU_DIR=/data/adb/<mod>/vdlu MODULE_DIR=/data/adb/modules/<mod> MODID=<mod> \
  sh $MODULE_DIR/vdlu/update.sh <cmd>
```

`rc 0` = ok, `rc != 0` = fel (orsak på stderr). `vdlu-verify` levereras av en annan komponent
(signatur i `INTERFACES.md §6`), motorn anropar den bara.

| cmd | gör |
|---|---|
| `check` | skrivskyddad DIFF, skriver ut `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, ändrar ingenting |
| `run` | full LIVE-cykel + förbereder REBOOT-hard, respekterar `cancel`, förlopp i `journal.json` |
| `resume` | återupptar den väntande transaktionen (`target.json`) från den aktuella fasen, idempotent, byter **inte** `.so` |
| `boot` | pre-zygote-läge: resume **+** byter `staged/*.vdlu-new` → stänger `PENDING_REBOOT`→`DONE`. Utan någon väntande transaktion kör den en ny cykel och tillämpar allt (inklusive `.so`) i en enda boot |
| `status` | skriver ut `journal.json` (eller `{"state":"idle"}`) |
| `cancel` | skapar `$VDLU_DIR/cancel`, ett pågående `run` stoppar vid nästa säkra punkt |

## Tillståndsmaskin (journal.json)

```
DIFFING -> PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

`DONE` endast när en om-hashning av ALLT stämmer. Om någon REBOOT-hard scenlades ⇒ `PENDING_REBOOT` (aldrig ett
falskt `DONE`). `ERROR` vid varje fel, utan att korrumpera modulen (de tillämpade LIVE-filerna återställs
från `rollback/<v>/`, inget "halvtillämpat som ljuger om det"). Den godartade utgången från `fetch`-fasen är **`DEFERRED`**:
nedladdningen sköts upp av `net_policy` (nätverk inte tillåtet), plan/target består och den återupptas vid nästa
check/boot (WebUI visar en blå infotoast "väntar på X-nätverk", inte ett fel). Även en `.zip` av modulen som väntar på
omstarten, eller en upptagen modul, slutar i `DEFERRED`.

## Rigor-garantier

- **FETCH:** grindas av `net_policy` (any/wifi/mobile, endast http/https, `file://` aldrig). Ett ej tillåtet nätverk ⇒
  `DEFERRED` (återupptagbart), utan att spendera data. Laddar bara ner det som saknas till `<sha>.part` (curl med
  `--connect-timeout` + `--speed-time`, hänger aldrig), dekomprimerar `gz` (toybox `gunzip`), kontrollerar `sha256sum` ==
  manifest, atomisk `mv` till `blobs/<sha>`. En cachad+ok blob hoppas över. Den kan seeda bloben från en oförändrad
  lokal fil (dedup/offline). **3 misslyckanden på samma blob = fasen avbryter utan att tillämpa något.** Den
  blir `FETCHED` först när ALLA planens blobbar finns+verifierade. Vid toolchain-uppsättning
  loggar den den upplösta TLS-tilliten (CA-sökväg + läsbarhet, buntstorlek och certantal) så att
  ett curl-`rc 77` vid boot är självförklarande i `boot.log`, vilket skiljer ett tomt lager från ett
  oläsbart (boot-fallet med SELinux-kontext).
- **APPLY** (endast från `FETCHED`): `live`/`soft` → backup till `rollback/<v>/` → `.vdlu-tmp` → `chmod` → verifiera →
  atomisk `rename`. `reboot` → materialiseras i `staged/<path>.vdlu-new` (rör INTE den levande inoden).
  `delete[]` → backup → ta bort (filer och länkar, aldrig en katalog). Idempotent (en fil som redan är på målets hash hoppas
  över, bara dess rättigheter sätts när versionen har ändrat dem). Ett fel återställer det som tillämpats, varje fil genom
  kopiering och rename.
- **COMMIT:** om-hashning av varje `live`/`soft`, först då skriver den `current.json`. Med förberedda filer ⇒
  `PENDING_REBOOT`. `boot` gör `mv -f staged/....vdlu-new $MODULE_DIR/<path>` (pre-zygote) + om-verifierar +
  `DONE`.
- **cancel:** kontrolleras mellan filer (säker punkt), tar bort den pågående `.vdlu-tmp`/`.part`, raderar `cancel`,
  lämnar journalen återupptagbar (`cancelled:true`, `error:null`).
- **mkdir-lås `$VDLU_DIR/lock.d`** serialiserar (flock är ogörligt på toybox, stale-recovery efter PID). Den
  TÅLMODIGA boot-retryn håller varken låset medan den väntar (`acquire_lock_try`+release mellan försök) eller ett
  wakelock, så den förblir batterisäker. En krasch/nätverk/omstart mitt i → `resume`/`boot` fortsätter.
- `boot` startas av post-fs-data, pre-zygote. När filer är förberedda väntar hooken på den, upp till 6 s, så att bytet av
  `.so` är klart innan någon process mappar den. När inget är förberett körs den i bakgrunden. Den tålmodiga boot-retryn
  aktiveras bara med en källa som inte är file (http) OCH `boot_retry_minutes>0`, och körs i bakgrunden.
- **profile=hardened** ⇒ `vdlu-verify` obligatoriskt på manifestet INNAN användning, fel = avbryt, nedgradering blockerad
  (monoton version). **trusted** ⇒ verify är best-effort, men varje blobs hash kontrolleras ALLTID.
  Nedgradering är blockerad även här: installera den äldre `.zip`-filen för att gå tillbaka.
- **Allowlist för module-update-nyckel (båda profiles):** `verify_manifest` avvisar, fail-closed, varje manifest vars `key_id` inte finns i den konfigurerade `key_id`-allowlisten (se INTERFACES §5/§6) INNAN pubnyckeln väljs, så att en nyckel med lägre tillit som bara ligger i keyringen (t.ex. en fingerprint-feed-nyckel) aldrig kan signera en flashless root-uppdatering. Standardsäkert när osatt: keyring med en nyckel = bara den enda nyckeln, keyring med flera nycklar = avvisad tills `key_id` är fastnålad.
- **Exkludering av tillitsankaret (VDLU#2):** engine IGNORERAR varje `vdlu/`-sökväg i en hämtad plan
  (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`, config). De hämtas, tillämpas eller raderas
  aldrig, även om ett signerat flöde bär dem. Ett flöde kan aldrig byta ut verifieraren eller
  signeringsnyckeln på enheten, tillitsankaret ändras bara genom en fullständig signerad om-flash, så
  en enda läckt signeringsnyckel kan inte bevara root över nätet.
- **Busy-defer (opt-in `apply_busy_file`):** med `apply_busy_file` satt (en absolut sökväg som
  värdmodulen rör vid under sina egna operationer, t.ex. en pågående backup) skjuts APPLY upp så länge
  den sökvägen finns, så att en uppdatering aldrig byter modulfiler mitt i en operation. Blobbarna är redan
  hämtade, så nästa trigger tillämpar utan någon om-nedladdning.
- **En `.zip` som väntar på omstarten:** hanteraren sparar en installerad `.zip` i `modules_update/<id>` och sätter den i
  modulens ställe vid nästa boot, utan att jämföra versioner. `run` tittar på den först. Identisk med den levande modulen
  (installeraren aktiverade den direkt) ⇒ den tas bort, annars skulle den ångra uppdateringen. Annorlunda ⇒ `DEFERRED`, och
  uppdateringen fortsätter efter omstarten.
- **Tillbaka till en äldre `.zip`:** en fil som saknas, är oförändrad sedan `current.json` och inte finns med i
  `vdlu/baseline.json` kom via flödet och försvann med flashningen, så den hämtas igen. En fil som finns med i baseline togs
  bort av installeraren och förblir borta.
- **Avskalade installationer (lite):** `vdlu/omit` listar vad denna `.zip` utelämnar, se INTERFACES §3.
- **Storlekstak:** 128 MiB per fil (`MAX_FILE_BYTES`) och 2 MiB per manifest (`MAX_MANIFEST_BYTES`),
  upprätthållna före läsning i både `update.sh` och `vdlu-verify` (anti dekompressionsbomb / anti-OOM).
- Degraderar graciöst: saknad binär / nätverk nere / disk full → ett tydligt fel på stderr + `state:ERROR` i
  journalen, utan att korrumpera modulen.

## JSON-parsning utan jq

En gron-stil-utplattare i `awk` (ren POSIX: `substr`/`index`/`gsub`/`split`/`printf` + lokala variabler som skickas som
parametrar) tokeniserar manifestet tecken för tecken och avger en `path<TAB>value`-rad per skalärt löv
(`files/0/sha256<TAB>ab..`, `version<TAB>6`, `delete/0<TAB>etc/x`). Robust mot kompakt ELLER prydligt utskriven
JSON. `sh` konsumerar den med `grep`/`cut`, planen per fil återmonteras i en 2:a `awk` till TSV
(`class st mode enc sha size path`), som blir `$VDLU_DIR/plan.tsv`.

## Tillståndsfiler (i `$VDLU_DIR`, Tier-2)

| fil | roll |
|---|---|
| `config` | key=value (`source`/`profile`/`channel`/`net_policy`/`key_id`/`apply_busy_file`/`boot_retry_*`/…, se INTERFACES §5) |
| `current.json` | manifest för den AKTIVA versionen (diff-bas), frånvarande = aldrig uppdaterad |
| `target.json` | fäst manifest för den pågående transaktionen (närvaro = aktiv transaktion), blir `current.json` vid `DONE` |
| `plan.tsv` / `plan.del` | plan + förlopp per fil (st) / sökvägar att ta bort |
| `journal.json` | förlopp för WebUI (regenereras vid varje övergång) |
| `blobs/<sha256>` | cache av verifierat originalinnehåll, töms när transaktionen är `DONE` |
| `rollback/<version>/<path>` | backup av överskrivna filer (ångra, behåller de senaste 3) |
| `staged/<path>.vdlu-new` | REBOOT-hard som väntar på byte vid boot |
| `lock.d/` | mkdir-lås (flock ogörligt på toybox, stale-recovery efter PID) |
| `prop.kept` | vilken publicerad `module.prop` den installerade motsvarar, när `vdlu/omit` behåller dess `updateJson` |
| `tools/<abi>/curl` | hämtad statisk curl (slim bootstrap), består över uppdateringar |
| `cancel` | avbrytningsbegäran |

<!-- doc-footer -->

---

> _Denna dokumentation genererades med Claude (Anthropic) och underhålls av VD171. Rättelser och förbättringar välkomnas, se [CONTRIBUTING.md](CONTRIBUTING.md)._
