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

> **Languages:** [English](../ENGINE.md) · [العربية](../ar/ENGINE.md) · Čeština · [Deutsch](../de/ENGINE.md) · [Español](../es/ENGINE.md) · [فارسی](../fa/ENGINE.md) · [Français](../fr/ENGINE.md) · [हिन्दी](../hi/ENGINE.md) · [Bahasa Indonesia](../id/ENGINE.md) · [Italiano](../it/ENGINE.md) · [日本語](../ja/ENGINE.md) · [한국어](../ko/ENGINE.md) · [Nederlands](../nl/ENGINE.md) · [Polski](../pl/ENGINE.md) · [Português](../pt/ENGINE.md) · [Русский](../ru/ENGINE.md) · [Svenska](../sv/ENGINE.md) · [ไทย](../th/ENGINE.md) · [Türkçe](../tr/ENGINE.md) · [Українська](../uk/ENGINE.md) · [Tiếng Việt](../vi/ENGINE.md) · [中文](../zh/ENGINE.md)

---

# VDLU engine (`update.sh`)

Flashless, inkrementální update klient pro moduly KSU/Magisk. Implementuje cyklus
`DIFF -> FETCH -> APPLY -> COMMIT` jako obnovitelnou transakci. Řídí se `INTERFACES.md` (zákonem
konvergence).

Čisté POSIX sh (mksh/busybox/toybox). **ŠTÍHLÉ:** závisí jen na toyboxu (`sha256sum`/`gzip`/`base64`/`date`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c`) +
vestavěném `ed25519-mini` (ed25519 verify, **žádný openssl na zařízení**) + statickém `curl`, který se **stáhne** při
prvním https updatu (WebUI provede `fetch()`, persistuje ho v Tier-2 a `install-tool` ověří jeho
podpis+hash PŘED použitím). `file://` curl nepotřebuje. Nulová závislost na `jq`.

## Vyvolání

```sh
VDLU_DIR=/data/adb/<mod>/vdlu MODULE_DIR=/data/adb/modules/<mod> MODID=<mod> \
  sh $MODULE_DIR/vdlu/update.sh <cmd>
```

`rc 0` = ok, `rc != 0` = chyba (důvod na stderr). `vdlu-verify` dodává jiná komponenta
(podpis v `INTERFACES.md §6`), engine ho jen volá.

| cmd | dělá |
|---|---|
| `check` | read-only DIFF, vypíše `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, nic nemění |
| `run` | plný LIVE cyklus + stageuje REBOOT-hard, respektuje `cancel`, průběh v `journal.json` |
| `resume` | obnoví čekající transakci (`target.json`) od aktuální fáze, idempotentní, **ne**swapuje `.so` |
| `boot` | režim pre-zygote: resume **+** swapuje `staged/*.vdlu-new` -> uzavře `PENDING_REBOOT`->`DONE`. Bez čekající transakce spustí čerstvý cyklus a aplikuje vše (včetně `.so`) v jednom bootu |
| `status` | vypíše `journal.json` (nebo `{"state":"idle"}`) |
| `cancel` | vytvoří `$VDLU_DIR/cancel`, probíhající `run` se zastaví v následujícím bezpečném bodě |

## Stavový automat (journal.json)

```
DIFFING -> PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

`DONE` až když přehašování VŠEHO souhlasí. Pokud byl stageován jakýkoli REBOOT-hard => `PENDING_REBOOT` (nikdy
falešné `DONE`). `ERROR` při jakémkoli selhání, bez poškození modulu (aplikované LIVE soubory se vrátí
z `rollback/<v>/`, nic "napůl aplikovaného, co o tom lze"). Neškodným výstupem fáze `fetch` je **`DEFERRED`**,
kdy stahování bylo odloženo `net_policy` (síť nepovolena), plan/target zůstávají a obnoví se při dalším
checku/bootu (WebUI zobrazí modrý info toast "waiting for X network", ne chybu). Když `.zip` modulu čeká
na restart nebo je modul zaneprázdněný, běh také končí v `DEFERRED`.

## Záruky přísnosti

- **FETCH:** hlídáno `net_policy` (any/wifi/mobile, jen http/https, `file://` nikdy). Nepovolená síť =>
  `DEFERRED` (obnovitelné), bez utracení dat. Stahuje jen to, co chybí, do `<sha>.part` (curl s
  `--connect-timeout` + `--speed-time`, nikdy se nezasekne), dekomprimuje `gz` (toybox `gunzip`), kontroluje `sha256sum` ==
  manifest, atomické `mv` do `blobs/<sha>`. Cachovaný+ok blob se přeskočí. Může naseedovat blob z nezměněného
  lokálního souboru (dedup/offline). **3 selhání na stejném blobu = fáze abortuje bez aplikace čehokoli.** Stane se
  `FETCHED` až když jsou VŠECHNY bloby plánu přítomné+ověřené. Při nastavení toolchainu loguje
  vyřešenou TLS důvěru (cesta k CA + čitelnost, velikost bundlu a počet certifikátů), takže
  curl `rc 77` při bootu je v `boot.log` samovysvětlující a rozliší prázdný store od
  nečitelného (případ SELinux kontextu při bootu).
- **APPLY** (jen z `FETCHED`): `live`/`soft` -> záloha do `rollback/<v>/` -> `.vdlu-tmp` -> `chmod` -> verify ->
  atomické `rename`. `reboot` -> materializuje do `staged/<path>.vdlu-new` (NEDOTÝKÁ se živého inode).
  `delete[]` -> záloha -> odstranit (soubory a odkazy, nikdy adresář). Idempotentní (soubor už na cílovém hashi se přeskočí, nastaví se jen jeho
  režim, pokud ho verze změnila). Selhání vrátí to, co bylo aplikováno, každý soubor přes kopii a `rename`.
- **COMMIT:** přehašování každého `live`/`soft`, teprve pak zapíše `current.json`. Se stageovanými soubory =>
  `PENDING_REBOOT`. `boot` provede `mv -f staged/....vdlu-new $MODULE_DIR/<path>` (pre-zygote) + znovu ověří +
  `DONE`.
- **cancel:** kontrolováno mezi soubory (bezpečný bod), odstraní rozpracované `.vdlu-tmp`/`.part`, smaže `cancel`,
  ponechá journal obnovitelný (`cancelled:true`, `error:null`).
- **mkdir-lock `$VDLU_DIR/lock.d`** serializuje (flock je na toyboxu nepoužitelný, stale-recovery podle PID).
  TRPĚLIVÝ boot-retry nedrží zámek během čekání (`acquire_lock_try`+release mezi pokusy) ani
  wakelock, takže je šetrný k baterii. Pád/síť/reboot uprostřed -> `resume`/`boot` pokračuje.
- `boot` spouští post-fs-data, pre-zygote. Když jsou stageované soubory, hook na něj čeká až 6 s, aby výměna `.so` proběhla dřív, než ho jakýkoli proces namapuje. Když není nic stageováno, běží na pozadí. Trpělivý boot-retry se zapojí jen se zdrojem, který není soubor (http), A ZÁROVEŇ při `boot_retry_minutes>0`, a běží na pozadí.
- **profile=hardened** => `vdlu-verify` povinné na manifestu PŘED použitím, selhání = abort, downgrade zablokován
  (monotónní verze). **trusted** => verify je best-effort, ale hash každého blobu se VŽDY kontroluje.
  Downgrade je zablokován i zde: pro návrat nainstalujte starší `.zip`.
- **Allowlist klíče pro module-update (oba profiles):** `verify_manifest` odmítá, fail-closed, jakýkoli manifest, jehož `key_id` není v nakonfigurované `key_id` allowlistu (viz INTERFACES §5/§6), NEŽ se vybere pubkey, takže klíč nižší důvěry, který jen leží v keyringu (např. klíč fingerprint-feedu), nikdy nemůže podepsat flashless root aktualizaci. Bezpečné ve výchozím stavu, když nenastaveno: keyring s jedním klíčem = jen ten jeden klíč, víceklíčový keyring = odmítnuto, dokud není `key_id` připnuto.
- **Vyloučení kotvy důvěry (VDLU#2):** engine IGNORUJE každou cestu `vdlu/` ve staženém plánu (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`, config). Ty se nikdy nestahují, neaplikují ani nemažou, i když je podepsaný feed nese. Feed nikdy nemůže vyměnit verifier ani podepisovací klíč na zařízení, kotva důvěry se mění jen úplným podepsaným re-flashem, takže jediný uniklý podepisovací klíč nemůže přetrvat root po síti.
- **Odklad kvůli zaneprázdnění (opt-in `apply_busy_file`):** s nastaveným `apply_busy_file` (absolutní cesta, které se hostitelský modul dotýká během svých vlastních operací, např. běžící záloha) je APPLY odložen, dokud ta cesta existuje, takže update nikdy nevymění soubory modulu uprostřed operace. Bloby jsou již stažené, takže další spoušť aplikuje bez opětovného stahování.
- **`.zip` čekající na restart:** správce drží nainstalovaný `.zip` v `modules_update/<id>` a při dalším bootu ho dosadí na místo modulu, bez porovnání verzí. `run` ho kontroluje jako první. Shodný s živým modulem (instalátor ho aktivoval hned) => odstraní se, jinak by aktualizaci vrátil zpět. Odlišný => `DEFERRED` a aktualizace pokračuje po restartu.
- **Návrat ke staršímu `.zip`:** soubor, který chybí, od `current.json` se nezměnil a není uveden v `vdlu/baseline.json`, přišel přes feed a při flashi se ztratil, takže se stáhne znovu. Soubor uvedený v baseline odstranil instalátor a nevrací se.
- **Lite instalace:** `vdlu/omit` uvádí, co tento `.zip` vynechává, viz INTERFACES §3.
- **Stropy velikosti:** 128 MiB na soubor (`MAX_FILE_BYTES`) a 2 MiB na manifest (`MAX_MANIFEST_BYTES`), vynucené před čtením v `update.sh` i `vdlu-verify` (anti dekompresní bomba / anti-OOM).
- Degraduje elegantně: chybějící binary / síť dole / plný disk -> jasná chyba na stderr + `state:ERROR` v
  journalu, bez poškození modulu.

## Parsování JSON bez jq

Flattener ve stylu gron v `awk` (čisté POSIX: `substr`/`index`/`gsub`/`split`/`printf` + lokály předané jako
parametry) tokenizuje manifest znak po znaku a emituje jeden řádek `path<TAB>value` na skalární list
(`files/0/sha256<TAB>ab..`, `version<TAB>6`, `delete/0<TAB>etc/x`). Robustní vůči kompaktnímu NEBO pretty-printed
JSON. `sh` ho konzumuje přes `grep`/`cut`, plán po souborech se znovu sestaví v 2. `awk` do TSV
(`class st mode enc sha size path`), které se stane `$VDLU_DIR/plan.tsv`.

## Stavové soubory (v `$VDLU_DIR`, Tier-2)

| soubor | role |
|---|---|
| `config` | key=value (`source`/`profile`/`channel`/`net_policy`/`key_id`/`apply_busy_file`/`boot_retry_*`/…, viz INTERFACES §5) |
| `current.json` | manifest AKTIVNÍ verze (diff base), chybí = nikdy neaktualizováno |
| `target.json` | připnutý manifest rozpracované transakce (přítomnost = aktivní transakce), stane se `current.json` při `DONE` |
| `plan.tsv` / `plan.del` | plán + průběh po souborech (st) / cesty ke smazání |
| `journal.json` | průběh pro WebUI (regenerováno při každém přechodu) |
| `blobs/<sha256>` | cache ověřeného původního obsahu, vyprázdní se, když transakce dosáhne `DONE` |
| `rollback/<version>/<path>` | záloha přepsaných souborů (undo, drží posledních 3) |
| `staged/<path>.vdlu-new` | REBOOT-hard čekající na swap při bootu |
| `lock.d/` | mkdir-lock (flock na toyboxu nepoužitelný, stale-recovery podle PID) |
| `prop.kept` | kterému publikovanému `module.prop` odpovídá ten nainstalovaný, když `vdlu/omit` zachovává jeho `updateJson` |
| `tools/<abi>/curl` | stažené statické curl (štíhlý bootstrap), persistuje napříč updaty |
| `cancel` | požadavek na zrušení |

<!-- doc-footer -->

---

> _Tato dokumentace byla vytvořena pomocí Claude (Anthropic) a spravuje ji VD171. Opravy a vylepšení jsou vítány, viz [CONTRIBUTING.md](CONTRIBUTING.md)._
