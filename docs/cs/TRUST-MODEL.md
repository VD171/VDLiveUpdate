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

> **Languages:** [English](../TRUST-MODEL.md) · [العربية](../ar/TRUST-MODEL.md) · Čeština · [Deutsch](../de/TRUST-MODEL.md) · [Español](../es/TRUST-MODEL.md) · [فارسی](../fa/TRUST-MODEL.md) · [Français](../fr/TRUST-MODEL.md) · [हिन्दी](../hi/TRUST-MODEL.md) · [Bahasa Indonesia](../id/TRUST-MODEL.md) · [Italiano](../it/TRUST-MODEL.md) · [日本語](../ja/TRUST-MODEL.md) · [한국어](../ko/TRUST-MODEL.md) · [Nederlands](../nl/TRUST-MODEL.md) · [Polski](../pl/TRUST-MODEL.md) · [Português](../pt/TRUST-MODEL.md) · [Русский](../ru/TRUST-MODEL.md) · [Svenska](../sv/TRUST-MODEL.md) · [ไทย](../th/TRUST-MODEL.md) · [Türkçe](../tr/TRUST-MODEL.md) · [Українська](../uk/TRUST-MODEL.md) · [Tiếng Việt](../vi/TRUST-MODEL.md) · [中文](../zh/TRUST-MODEL.md)

---

# Bezpečnostní politika a model důvěry

VDLiveUpdate (VDLU) aplikuje **flashless root aktualizace** na živý modul: zapisuje
do `/data/adb/modules/<mod>` a swapuje Zygisk `.so` při bootu. Každé pole
staženého manifestu (`path`, `sha256`, `delete[]`, `mode`, ...) je **nepřátelský vstup**.
Otrávený feed nebo MITM ho doručí. Tato stránka je model důvěry a politika odpovědného
zveřejnění. Pro úplný kontrakt švu viz [`INTERFACES.md`](INTERFACES.md),
a interní mechaniku engine/producer v [`ENGINE.md`](ENGINE.md) a
[`PRODUCER.md`](PRODUCER.md), wiki stránka **Security-and-Trust-Model** nese
stejný model pro čtenáře mimo repo.

## Podporované verze

Bezpečnostní opravy přistávají v nejnovějším `ENGINE_VERSION`, podepsaný manifest deklaruje
minimální engine, který potřebuje, přes `engine_min`, a engine na zařízení odmítne manifest,
který žádá víc, než implementuje. Od starších vendorovaných enginů se očekává, že udělají
**re-vendor**, aby pobraly opravu, ne že se budou patchovat na místě.

| ENGINE_VERSION | stav |
|---|---|
| 16 (aktuální) | podporováno: zařízení bez `curl` stahuje přes `wget` z busyboxu a bez sítě to oznámí |
| 15 | nahrazeno: když není místo na záložní kopie, nic se nevymění, vrácení zpět odstraní jen to, co vytvořila sama aktualizace, a `.zip`, který se ještě rozbaluje, zůstane nedotčen |
| 14 | nahrazeno: soubor, který přinesla novější verze, se po návratu ke staršímu `.zip` nainstaluje znovu, `.zip` čekající na restart se respektuje a ten, který už je živý, nemůže aktualizaci vrátit zpět, plný disk ani výpadek napájení nezpůsobí ztrátu čekající aktualizace ani useknutý soubor, `delete[]` nikdy neodstraní adresář a lite instalace zůstává lite (`vdlu/omit`) |
| 13 | nahrazeno: každý `run`/`resume` končí v koncovém stavu žurnálu (`ERROR` s důvodem, `DONE` nebo `DEFERRED`), požadavek na zrušení zaniká se svou transakcí a ochrany proti stejné verzi a downgradu platí i bez `current.json` |
| 12 | nahrazeno: `run` nebo `boot`, který nemá co použít, už nenechává žurnál ve stavu `DIFFING` a zámek, který právě získává jiný proces, se nikdy nepovažuje za zastaralý |
| 11 | nahrazeno: feed, jehož `version` se rovná nainstalovanému `versionCode`, se nikdy znovu neaplikuje na živý strom (`validate_meta` vrací aktuální, pro profily trusted i hardened), takže feed se stejnou verzí nemůže znovu zhašovat a přepsat změnu v zařízení, vydání jsou neměnná a vždy zvyšují versionCode, takže feed se stejnou verzí nikdy není legitimní dopředná aktualizace |
| 10 | nahrazeno: `clear_stale_journal` nyní běží i na začátku run/resume (nejen při bootu), takže modul přeflashovaný na vyšší `versionCode` neobnoví zastaralý downgrade plán před restartem (uzavírá okno vrácení před feedem před restartem) |
| 9 | nahrazeno: příkaz `check` vždy vrací parsovatelný JSON (`busy`/`offline`/`check_failed`, nikdy prázdnou odpověď) a omezuje čas stažení manifestu, takže WebUI zůstává responzivní během souběžného check |
| 8 | nahrazeno: redukce plánu zohledňující ABI (zahodí cesty jiných ABI, aby instalace ořezaná na jedno ABI přestala znovu stahovat strom universal-full, čistá redukce po `validate_plan`, fail-safe když ABI zařízení nelze zjistit) |
| 7 | nahrazeno: nikdy nevracet modul, který je před feedem (živě nainstalovaný `versionCode` tvoří spodní hranici verze "from"), self-heal při bootu zastaralého downgrade plánu |
| 6 | nahrazeno: self-heal při bootu pro zastaralý journal s `target <= 0` (baseline 0 po odstraněném stubu už neřídí žádné UI ani boot akci) |
| 5 | nahrazeno: vyloučení kotvy důvěry na straně enginu (adresář `vdlu/` je ignorován, i když ho feed nese), stropy 128 MiB na soubor / 2 MiB na manifest |
| 4 | nahrazeno: allowlist `key_id`, odmítnutí paths s dot-segmentem/trailing-slashem, stropy velikosti, lock v check-time |
| <= 3 | nepodporováno: re-vendorovat aktuální engine |

Jakákoli změna ověřování enginu nebo apply logiky zvyšuje `ENGINE_VERSION`.

## Nahlášení zranitelnosti

Nahlas soukromě. **Neotvírej** veřejný issue, PR ani forum post kvůli bezpečnostnímu
bugu. Použij kontakty projektu (viz [`CONTRIBUTING.md`](../CONTRIBUTING.md)):

- Telegram: **@VD_Priv8** (https://t.me/VD_Priv8)
- Kanál: **@Priv8_VD** (https://t.me/Priv8_VD)
- E-mail: **vd.priv8@pm.me**

Prosím přilož verzi enginu, `profile` v použití, a manifest nebo feed, který
problém reprodukuje. Opravy se vydávají jako nový `ENGINE_VERSION` s položkou v
`CHANGELOG.md`, načasování zveřejnění zkoordinuj ve vlákně hlášení.

## Model důvěry

- **Oddělené (detached) ed25519 podpisy.** Producer podepisuje kanonický manifest na
  PC (openssl), zařízení ověřuje vestavěným `ed25519-mini`, **žádný openssl na
  zařízení**. Podepsaná zpráva je sha256 hex manifestu bez jeho pole `sig`
  (klíče seřazené, kompaktní, UTF-8), takže podpis a verify odvodí stejné bajty na dvou
  runtimech bez JSON knihovny na zařízení.
- **Keyring = RAW 32bajtové pubkeye**, flash-only. Keyring zařízení dodává `<key_id>.pub`
  jako holý 32bajtový klíč (nikdy PEM), `vdlu-pack` **vylučuje** keyring a
  `verify/` binárky z feedu, takže manifest nikdy nemůže přepsat kotvu důvěry
  na zařízení po síti.
- **Vyloučení kotvy důvěry na straně enginu (VDLU#2).** Nezávisle na výše uvedeném vyloučení
  na straně produceru engine na zařízení **ignoruje** každou cestu `vdlu/` (`update.sh`,
  `vdlu-verify`, `verify/*`, `keyring/*`, config) ve staženém plánu. Nikdy je nestahuje,
  neaplikuje ani nemaže, i když je feed nese. Publikovaný feed dodává celý strom modulu,
  včetně `vdlu/`, takže engine tyto cesty tiše zahodí, místo aby manifest odmítl: modul se
  přesto aktualizuje a kotva důvěry se mění jen úplným podepsaným re-flashem. Jediný uniklý
  podepisovací klíč už nemůže vyměnit verifier ani podepisovací klíč po síti a přetrvat root.
- **Allowlist `key_id` pro module-update (fail-closed, před výběrem pubkey).** Keyring
  může legitimně nést víc než jeden klíč (například klíč fingerprint-feedu nižší
  důvěry vedle release klíče). Než se `<key_id>.pub` vůbec vybere, `verify_manifest`
  odmítne jakýkoli manifest, jehož `key_id` není v nakonfigurovaném allowlistu, v **obou**
  profiles, a zrcadlí vyřešenou množinu do `vdlu-verify` přes `VDLU_KEYID_ALLOW`. To
  uzavírá obchvat, kde by uniklý klíč nižší důvěry mohl jinak podepsat plnou flashless
  root aktualizaci. Bezpečné ve výchozím stavu, když `key_id` není nastaveno: keyring
  **s jedním klíčem** se automaticky připne na ten jeden klíč, **víceklíčový** keyring je odmítnut, dokud není `key_id`
  připnuto (oddělené čárkou pro rotaci).
- **Kořen důvěry fingerprint-feedu je oddělený, připnutý path** s vlastním klíčem, nikdy
  není dosažitelný skrze výše uvedený module-update path.
- **Baseline je lokální důvěryhodné seed.** `baseline.json` dorazí uvnitř flashnutého zipu
  (hranice důvěry instalace), takže je nepodepsaný a bez klíče a **neprochází** přes
  `vdlu-verify`, ověřuje se jen manifest **stažený** z feedu. To drží
  podepisovací klíč mimo CI.

## Fail-closed záruky

- **`validate_plan` běží před jakýmkoli fetchem nebo apply.** V `do_diff`, fail-closed,
  odmítne **celý** manifest, pokud je nějaký `path` absolutní, obsahuje segment `..` nebo `.`,
  končí na `/`, nebo drží řídicí znak, pokud nějaký `sha256` není
  `^[0-9a-f]{64}$`, nebo pokud je nějaký `mode`/`class`/`enc` neplatný. Žádné nepřátelské pole nedosáhne
  shellu, a `cmd_check` nenese žádnou `system()` interpolaci.
- **Zadržení path.** Každý zápis i mazání je omezen na `MODULE_DIR` přes
  `contained()`: apply, delete, i reboot `stage_file` procházejí stejnou stráží.
  Symlinky ve stromu producer přeskakuje (nikdy nevynesou obsah zvenčí).
- **Dva profiles, fail-closed inverzí.** `trusted` (soukromý, SSH-stageovaný zdroj) je
  **jediný** opt-in k best-effort verify, **jakákoli** jiná hodnota (včetně překlepu,
  koncové mezery/CR, nebo jiné velikosti písmen) je brána jako `hardened`, kde platný
  podpis je **povinný** a selhání abortuje. `sha256` každého blobu se kontroluje v
  obou profiles.
- **Podpis + hash před jakýmkoli spuštěním nástroje.** Stažený statický `curl` běží jako root, takže
  `install-tool` ověří podpis tools-manifestu (ed25519-mini, povinný v **jakémkoli**
  profile) a hash curlu **před** tím, než je nainstalován a spuštěn. Sig+hash před
  execem uzavírá RCE.
- **Obnovitelná, pin-safe transakce.** Manifest v letu je připnutý v `target.json`.
  Pád, ztráta sítě, nebo reboot se obnoví z journalu bez opětovného rozhodování o plánu.
  Downgrade je zablokován (monotónní `version`), podepsané pole `module` se musí rovnat
  `MODID`, a `delete[]` běží jen při `finalize_done` (`PENDING_REBOOT` nemaže
  nic). Nic není nikdy "hotovo" bez úplného přehašování, nic se nepřepisuje bez
  zálohy `rollback/<v>/` napřed.

## Zpevnění (defense in depth)

- **Stropy velikosti.** Manifest, tools-manifest, a download path `wget`/`head -c`
  bez curlu jsou všechny omezeny před čtením (anti-OOM / anti-flood). Blob selže
  ve své fázi po 3 pokusech. Stropy jsou **128 MiB na soubor** (`MAX_FILE_BYTES`) a **2 MiB pro
  manifest** (`MAX_MANIFEST_BYTES`), vynucené v `update.sh` a zrcadlené v `vdlu-verify`.
- **Lock v check-time.** `check` bere mkdir-lock před přestavbou svého pracovního adresáře, takže
  souběžný run proti němu nemůže závodit.
- **Zadržení stagingu.** `stage_file` má stejnou `contained()` stráž jako primitiva
  živého apply, takže ani stageovaný reboot-hard path nemůže uniknout z `MODULE_DIR`.
- **TLS je defense in depth, ne kořen důvěry.** Statický curl používá mbedTLS s
  Android trust storem (`--capath`, override `ca_path`), zárukou integrity je
  ed25519 podpis, kontrola certu je druhá vrstva.

## Viz také

- [`INTERFACES.md`](INTERFACES.md): neměnný kontrakt švu (§5 config, §6 podpis, §11 toolchain).
- [`ENGINE.md`](ENGINE.md): engine na straně zařízení a jeho stavový automat.
- [`PRODUCER.md`](PRODUCER.md): packing, podepisování, kanonikalizace, a rotace klíčů.
- Wiki: **Security-and-Trust-Model**.

<!-- doc-footer -->

---

> _Tato dokumentace byla vytvořena pomocí Claude (Anthropic) a spravuje ji VD171. Opravy a vylepšení jsou vítány, viz [CONTRIBUTING.md](CONTRIBUTING.md)._
