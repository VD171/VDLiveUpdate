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

# Security and Trust Model

VDLU aktualizuje modul na místě, přes síť, jako root. To je spousta síly namířené na soubor, který pochází z feedu, takže celý engine je postaven na jediném předpokladu:

> **Každé pole v manifestu je nepřátelský vstup.**

Feed může být otráven u zdroje, nebo vyměněn a zkomolen při přenosu MITM útočníkem. Když se to stane, manifest stále dorazí vypadající jako manifest: nese cesty souborů, řetězce `sha256`, seznam `delete[]`, módy, třídy a příznak kódování. VDLU žádný z nich nepovažuje za důvěryhodný. Ověří celý plán dříve, než stáhne jediný bajt, a nikdy nenechá hodnotu manifestu dosáhnout shellu.

Tato stránka je úplný příběh důvěry. Viz [[Feed Format]] pro schéma manifestu, které ověřuje, a [[Engine]] pro to, kde tyto kontroly sedí v transakci DIFF -> FETCH -> APPLY -> COMMIT.

---

## Podporované verze

Bezpečnostní opravy přistávají v nejnovějším `ENGINE_VERSION`. Podepsaný manifest deklaruje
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

---

## Základní myšlenka: fail-closed, dříve než se cokoli stane

`validate_plan()` běží uvnitř fáze `check`/diff, **dříve** než jakýkoli fetch a **dříve** než jakákoli aplikace. Prochází každý záznam v plánovaném stromu souborů a každý záznam v `delete[]`, a pokud je jediný záznam chybný, **zamítne celý manifest** a transakce nikdy nezačne. Není žádné částečné přijetí, žádné "přeskoč špatný a aplikuj zbytek". Jedno špatné pole otráví dávku, záměrně.

Manifest je přijat jen tehdy, pokud **všechny** tyto podmínky platí pro **každý** záznam:

| Pole | Pravidlo | Proč |
|---|---|---|
| `path` | není absolutní, žádná komponenta `..`, žádná komponenta `.`, žádné úvodní `./`, žádné vložené `/./`, žádné koncové lomítko, žádný řídicí znak (tab / nový řádek) | cesta musí zůstat uvnitř `MODULE_DIR`, absolutní cesta nebo cesta s `..` je zápis kamkoli |
| `sha256` | odpovídá přesně `^[0-9a-f]{64}$` | ne-hex sha by se jinak interpoloval do cesty shellu, je to obsahová adresa, takže musí být čistý hex digest a nic jiného |
| `mode` | jen oktalové (`[0-7]`) | řetězec módu se stane argumentem `chmod` |
| `size` | jen číslice, a `<=` stropu velikosti enginu | omezuje stažení a dekompresi |
| `class` | přesně `live`, `soft` nebo `reboot` | třída rozhoduje, zda se soubor aplikuje naostro nebo je připraven pro restart |
| `enc` | přesně `raw` nebo `gz` | kódování rozhoduje, zda se blob gunzipuje |
| záznamy `delete[]` | stejná pravidla cest jako výše | záznam `delete[]` řídí odstranění, nekontrolované `..` by bylo `rm` mimo strom |

Protože toto běží jako první, otrávený manifest nikdy nemůže zapsat mimo modul, nikdy smazat mimo modul a nikdy vložit ne-hex token do příkazové řádky.

### Hodnoty manifestu se nikdy nedotknou shellu

Druhá polovina pravidla: i poté, co hodnota projde validací, se nikdy neinterpoluje do `sh` a nikdy nepředá do `awk system()`. Příkaz check byl záměrně přepsán tak, aby neobsahoval žádné volání `system()`. Obsahové adresování odvede zbytek práce: blob se stáhne podle jeho `sha256`, zapíše do cesty cache pojmenované podle stejného `sha256`, a stažené bajty se znovu zahashují a porovnají dříve, než se cokoli aplikuje. Hodnota, která není čistý 64-hex digest, se tak daleko nikdy nedostane, protože `validate_plan()` ji již zamítl.

### Druhá linie obrany v čase aplikace

`validate_plan()` blokuje `..` **lexikálně**, ale již existující symbolický odkaz uvnitř stromu by stále mohl přesměrovat zápis. Takže v čase aplikace `contained()` vyřeší skutečnou cílovou cestu a potvrdí, že sedí pod základnou modulu, selhávajíc fail-closed, když ji nemůže vyřešit. Zápisy jsou atomické (zápis do dočasného jména, pak `rename` přes cíl) a každé přepsání se nejprve zálohuje do `rollback/`. Neúspěšná záloha přeruší aplikaci místo přepsání bez záchranné sítě.

---

## Dva profily

VDLU běží v jednom ze dvou profilů důvěry, nastaveného pomocí `profile=` v konfiguraci.

### `hardened` (veřejný výchozí)

- **Podpis je povinný.** Manifest musí nést platný ed25519 podpis z klíče v keyringu na zařízení, nebo transakce přeruší.
- **Downgrade je zablokován.** Manifest, jehož `version` je nižší než nainstalovaná verze, je odmítnut. Útočník vás nemůže vrátit na známý zranitelný build.
- To je profil pro jakýkoli modul distribuovaný veřejnosti přes `https://`.

### `trusted` (privátní, SSH-připravený zdroj)

- Ověření podpisu je **best-effort**: zdroj je privátní `file://` nebo SSH-připravený feed, který řídíte, takže chybějící nebo neověřitelný podpis tvrdě nepřeruší.
- **Ale `sha256` každého blobu se stále vždy kontroluje.** `trusted` uvolňuje *kdo podepsal manifest*, nikdy *zda bajty odpovídají plánu*. Integrita obsahu je nezměnitelná v obou profilech.

---

## Fail-closed inverze

To je ta jemná část a je to část, kterou většina systémů dělá špatně.

`trusted` je **jediný** řetězec, který se přihlašuje k uvolněnému ověření. Engine netestuje "je to `hardened`?" Testuje "je to **ne** `trusted`?":

```sh
prof=$(cfg profile hardened | tr -d '[:space:]')
...
if [ "$prof" != trusted ]; then
    # signature mandatory
fi
```

Takže **cokoli** jiného než doslovné `trusted` se vyřeší na chování hardened:

- řádek zcela chybí -> hardened
- překlep jako `hardend` -> hardened
- `trusted ` s koncovou mezerou, nebo `\r` z CRLF -> hardened
- `Trusted` se špatným písmenem -> hardened
- hodnota zkomolena MITM -> hardened

Dřívější verze nastavovala *chybějící* řádek na hardened jako výchozí, což stále nechávalo poškozenou *hodnotu* propadnout na otevřenou cestu. To bylo fail-open: zkomolený řetězec profilu mohl tiše přijmout nepodepsaný manifest, a nepodepsaný manifest znamená `.so` dodanou útočníkem vyměněnou pod MITM, což je vzdálené spuštění kódu na úrovni root. Inverze to uzavírá. Jediný způsob, jak získat uvolněné ověření, je napsat `trusted` přesně, a i tehdy se hashe blobů kontrolují. Engine nikdy není jeden překlep od přijetí nepodepsaného kódu. (`tr -d` odstraní zbloudilé bílé znaky, takže legitimní `trusted` s nedbalými mezerami není nesprávně zamítnuto, aniž by se znovu otevřela ta díra.)

**Tento test je nosný. Musí zůstat `!= trusted` a nikdy se nesmí stát `== hardened`.**

---

## Manifest je vázán na modul

Jediný release klíč podepisuje mnoho modulů. Takže manifest, který je platně podepsán, pro *jiný* modul, by v principu mohl být servírován tomuto (chybná konfigurace feedu, výměna zdroje nebo MITM přesměrování) a jeho podpis by vyšel.

VDLU to uzavírá vazbou: podepsané pole `module` uvnitř manifestu se musí rovnat `MODID` této instalace, nebo je manifest zamítnut jako feed pro jiný modul. Protože `module` je uvnitř podepsané kanonické formy, útočník ho nemůže změnit bez porušení podpisu. Platně podepsaný feed pro modul B prostě nelze aplikovat na modul A.

---

## Štíhlý ověřovač na zařízení

Ověření na zařízení používá **ed25519-mini**, nepatrný kontrolér jen pro ověření postavený na TweetNaCl (public domain). Na zařízení **není žádný `openssl`**.

- Záznam keyringu je **syrový 32-bajtový veřejný klíč**, uložený jako `keyring/<key_id>.pub`. (PEM veřejný klíč je artefakt jen na straně PC. Kopírování PEM do keyringu zařízení rozbije ověření, protože ověřovač očekává přesně 32 syrových bajtů.)
- `vdlu-verify <manifest.json> <keyring_dir>` rekonstruuje kanonickou formu (text manifestu s odstraněným polem `sig`, kompaktní, seřazené klíče), zahashuje ji na 64-znakovou hex zprávu, kterou podpis pokrývá, dekóduje base64 podpis, zkontroluje, že má 64 bajtů, a požádá `ed25519-mini <pub32> <msg> <sig64>` o verdikt. rc 0 = platný, cokoli jiného = zamítnutí.
- Pro každé ABI existuje jeden binární soubor (arm64-v8a, armeabi-v7a, x86, x86_64), linkovaný jen proti bionic, s `PROVENANCE.json` připínajícím přesně zdroje TweetNaCl, hash wrapperu a build flagy, takže věc běžící jako root je auditovatelná.
- `key_id` z manifestu je sám sanitizován (žádné `/`, žádné `..`, žádné uvozovky) dříve, než se použije k výběru souboru keyringu, takže nemůže uniknout z adresáře keyringu.

### Keyring je flash-only, verify-not-copy, stabilní

Keyring se dodává uvnitř modulu v čase flashe a update engine ho nepřepisuje. Při znovu-vendorování zní pravidlo **verify, do not copy**: keyring se mění jen při záměrné rotaci klíče, nikdy jako vedlejší efekt aktualizace.

### Rotace klíče nezabije starší instalace

Když se podpisový klíč rotuje, keyring dodává **jak aktuální, tak předchozí syrový veřejný klíč**. Ověřovač vybírá soubor klíče podle `key_id` manifestu, takže feed stále podepsaný starým klíčem se ověří proti starému pubkey a feed podepsaný novým klíčem se ověří proti novému. Zařízení, které neaktualizovalo za rotaci, funguje dál. Nic nezůstane uvízlé.

---

## Allowlist `key_id` pro aktualizaci modulu

Rotace klíče už znamená, že keyring může legitimně obsahovat více než jeden klíč, a modul jich může obsahovat více i z druhého důvodu: může dodávat klíč nižší důvěry, který podepisuje *jiný* feed. Fingerprint feed je přesně takový případ. Modul může nést úzce vymezený klíč, jehož jediným úkolem je podepisovat fingerprint feed, sedící ve stejném keyringu hned vedle release klíče, který podepisuje modul samotný.

To nastoluje otázku, kterou samotný příběh rotace nezodpovídá: jakmile v keyringu žijí dva klíče, *který* z nich smí podepsat **aktualizaci modulu**? Aktualizace modulu je to nejmocnější, oč může manifest požádat, protože přepisuje soubory, které zařízení spouští jako root. Ověřovač dříve vybral pubkey pojmenovaný `key_id` manifestu a přijal jakýkoli klíč, který náhodou byl v keyringu přítomen. Takže klíč fingerprint feedu nižší důvěry, kdyby unikl, by mohl podepsat manifest aktualizace modulu a zařízení by ho ctilo. To je obejití kořene důvěry: klíč určený pro jeden úzce vymezený úkol by mohl pohánět plnou flashless root aktualizaci.

Oprava připíná přijímané `key_id` aktualizace modulu na fail-closed **allowlist**, kontrolovanou **dříve**, než je pubkey vůbec vybrán. Konfigurační klíč je `key_id` a engine ho vyhodnocuje takto:

- **Keyring s jediným klíčem automaticky připne tento jeden klíč.** Běžný případ nepotřebuje žádnou konfiguraci: pokud keyring obsahuje přesně jeden klíč, tento klíč *je* allowlist a nic jiného nemůže podepsat aktualizaci modulu.
- **Keyring s více klíči musí nastavit `key_id`.** Ve chvíli, kdy se objeví druhý klíč, engine odmítá hádat. Selže fail-closed s "multiple keys in keyring; config must pin key_id", dokud konfigurace nepojmenuje klíč (nebo klíče, oddělené čárkami během okna rotace), který smí podepisovat aktualizace modulu.

Protože kontrola běží před výběrem pubkey, manifest pojmenující klíč, který je přítomen, ale není na allowlistu, je odmítnut, aniž by ověřovač ten klíč kdy načetl. Vyhodnocená množina se zrcadlí do `vdlu-verify` skrze `VDLU_KEYID_ALLOW`, takže štíhlý kontrolér na zařízení vynucuje totéž připnutí a oba se nemohou rozcházet. To platí v **obou** profilech: `hardened` i `trusted` oba konzultují allowlist, protože allowlist rozhoduje, *který klíč* je platným kořenem aktualizace modulu, nikoli *zda* je podpis vyžadován.

Fingerprint feed si drží vlastní samostatný připnutý kořen důvěry, `FEED_KEY_ID`. Je to odlišný kořen s odlišným úkolem, nikdy nedosažitelný skrze výše uvedenou cestu aktualizace modulu, takže připnutí allowlistu aktualizace modulu se ho nedotkne a uniklý klíč feedu stále nemůže podepsat aktualizaci modulu. Tato změna zvýšila `ENGINE_VERSION` na 4.

---

## Vyloučení kotvy důvěry na straně enginu

Výše uvedený allowlist rozhoduje, *který* klíč smí podepsat aktualizaci modulu. Pozdější změna (`ENGINE_VERSION` 5) uzavírá sousední riziko z druhé strany: čeho se platně podepsaný feed vůbec smí dotknout. Publikovaný feed nese celý strom modulu a tento strom zahrnuje modulův vlastní adresář `vdlu/`: engine, shim `vdlu-verify`, binárky `verify/`, keyring a config. To je kotva důvěry. Kdyby je aktualizace mohla přepsat, jediný uniklý podepisovací klíč by mohl dodat nový ověřovač nebo nový keyring a přetrvat root donekonečna.

Engine proto **ignoruje** každou cestu `vdlu/` ve staženém plánu. Nikdy je nestahuje, neaplikuje ani nemaže, i když je manifest uvádí, a manifest ani neodmítne: zbytek modulu se přesto aktualizuje normálně a jen cesty `vdlu/` se tiše zahodí. Kotva důvěry se může změnit **jen** úplným podepsaným re-flashem zipu modulu, nikdy po síti. To doplňuje vyloučení na straně produceru v `vdlu-pack` (které tyto cesty vůbec drží mimo feed) o druhou, nezávislou pojistku na zařízení. Táž změna také snížila stropy zpevnění na **128 MiB na soubor** a **2 MiB na manifest**. Nahlásil Solomag (VD-Modules#1).

---

## Co uzavírá tools-manifest

Štíhlý bootstrap fetche stáhne statické `curl` při prvním použití pro moduly, které nedodávají vlastní. Protože ten binární soubor běží jako root, jeho vlastní podpis manifestu (ed25519-mini) a jeho hash jsou **povinné v jakémkoli profilu**, včetně `trusted`, dříve než se kdy nainstaluje nebo spustí. Webview je jen transport. Důvěra pochází z podpisu a kontroly hashe na zařízení, nikdy z faktu, že stažení uspělo.

---

## Co útočník NEMŮŽE udělat

I když vlastní feed, nebo sedí na drátě jako plný MITM, útočník nemůže:

- **Zapsat mimo modul.** Absolutní cesty, `..`, `.`, řídicí znaky a koncová lomítka jsou všechny zamítnuty dříve než jakákoli aplikace a přesměrování symbolického odkazu je znovu zachyceno v čase aplikace.
- **Smazat mimo modul.** Záznamy `delete[]` procházejí stejnou validací cest.
- **Vložit příkaz.** Žádná hodnota manifestu se neinterpoluje do shellu nebo `awk system()`. `sha256` musí být čistý 64-hex nebo je celý manifest zamítnut.
- **Dodat nepodepsaný kód veřejné instalaci.** `hardened` činí podpis povinným a profil je fail-closed inverze, takže žádný překlep nebo zkomolená hodnota to nesníží.
- **Podepsat aktualizaci modulu klíčem nižší důvěry.** `key_id` aktualizace modulu je připnut na fail-closed allowlist, kontrolovanou dříve, než je pubkey vybrán, takže uniklý klíč fingerprint feedu sdílející keyring nemůže podepsat plnou root aktualizaci.
- **Servírovat zde podepsaný feed jiného modulu.** Podepsané pole `module` se musí rovnat tomuto `MODID`.
- **Vrátit vás zpět.** Downgrade je zablokován ve všech profilech.
- **Poškodit blob nezjištěně.** Každý stažený blob se znovu zahashuje proti manifestovému `sha256` v obou profilech. Neshoda po třech pokusech fázi přeruší, aniž by se cokoli aplikovalo.
- **Vyměnit falešný root fetcher.** Bootstrapované `curl` se kontroluje podpisem a hashem dříve, než se nainstaluje nebo spustí, v každém profilu.
- **Napůl aplikovat poškozenou aktualizaci.** Transakce dosáhne `DONE` jen tehdy, když opětovné zahashování všeho souhlasí. Neúspěšná aplikace se vrátí zpět místo přepsání bez zálohy.

---

Viz také: [[Feed Format]] pro schéma manifestu, [[Engine]] pro transakci, ve které tyto kontroly žijí, a [[Architecture]] pro velký obraz.
