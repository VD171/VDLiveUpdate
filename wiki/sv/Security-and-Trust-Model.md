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

# Säkerhets- och förtroendemodell

VDLU uppdaterar en modul på plats, över nätverket, som root. Det är mycket makt riktat mot en fil som kommer från ett flöde, så hela motorn är byggd på ett enda antagande:

> **Varje fält i manifestet är fientlig indata.**

Ett flöde kan förgiftas vid källan, eller bytas ut och förvanskas i transit av en MITM. När det händer anländer manifestet ändå och ser ut som ett manifest: det bär filsökvägar, `sha256`-strängar, en `delete[]`-lista, lägen, klasser och en kodningsflagga. VDLU behandlar inget av detta som pålitligt. Den validerar hela planen innan den laddar ner en enda byte, och den låter aldrig ett manifestvärde nå ett skal.

Denna sida är den fullständiga förtroendeberättelsen. Se [[Feed Format]] för manifestschemat den validerar, och [[Engine]] för var dessa kontroller sitter i DIFF -> FETCH -> APPLY -> COMMIT-transaktionen.

---

## Versioner som stöds

Säkerhetsfixar landar i den senaste `ENGINE_VERSION`. Ett signerat manifest deklarerar den
minimala engine det behöver via `engine_min`, och engine på enheten vägrar ett manifest som
ber om mer än den implementerar. Äldre vendorade engine förväntas bli **om-vendorade** för att
plocka upp en fix, inte efterlappade på plats.

| ENGINE_VERSION | status |
|---|---|
| 16 (aktuell) | stöds: en enhet utan `curl` laddar ner med `wget` från busybox, och utan nätverk meddelas det |
| 15 | ersatt: utan plats för säkerhetskopiorna byts ingenting ut, en återställning tar bara bort det som uppdateringen själv skapade, och en `.zip` som fortfarande packas upp lämnas orörd |
| 14 | ersatt: en fil som en nyare version förde med sig installeras igen efter återgång till en äldre `.zip`, en `.zip` som väntar på omstarten respekteras och en som redan är aktiv kan inte ångra en uppdatering, en full disk eller ett strömavbrott kan varken förlora en väntande uppdatering eller lämna en avklippt fil, `delete[]` tar aldrig bort en katalog, och en avskalad installation (lite) förblir lite (`vdlu/omit`) |
| 13 | ersatt: varje `run`/`resume` slutar i ett sluttillstånd i journalen (`ERROR` med orsaken, `DONE` eller `DEFERRED`), en avbrottsbegäran upphör med sin egen transaktion, och skydden mot samma version och nedgradering gäller även utan `current.json` |
| 12 | ersatt: en `run` eller `boot` utan något att tillämpa lämnar inte längre journalen i `DIFFING`, och ett lås som en annan process just håller på att ta misstas aldrig för ett inaktuellt |
| 11 | ersatt: ett flöde vars `version` är lika med det installerade `versionCode` återappliceras aldrig över det levande trädet (`validate_meta` returnerar "aktuell" för både profilen trusted och hardened), så ett flöde med samma version kan inte omhasha och skriva över en ändring på enheten, releaser är oföränderliga och höjer alltid `versionCode`, så ett flöde med samma version är aldrig en legitim framåtuppdatering |
| 10 | ersatt: `clear_stale_journal` körs nu även i början av run/resume (inte bara vid boot), så att en modul omflashad till ett högre `versionCode` inte återupptar en inaktuell downgrade-plan före en omstart (stänger fönstret för att återställa före flödet före omstarten) |
| 9 | ersatt: verbet `check` returnerar alltid parsebar JSON (`busy`/`offline`/`check_failed`, aldrig ett tomt svar) och begränsar manifest-fetch-tiden, så att WebUI förblir responsiv under en samtidig check |
| 8 | ersatt: ABI-medveten plan-reduktion (tar bort paths för andra ABI:er så att en per-ABI beskuren install slutar återhämta universal-full-trädet, en ren reduktion efter `validate_plan`, fail-safe när enhetens ABI inte kan upptäckas) |
| 7 | ersatt: aldrig återställa en modul som ligger före flödet (den live-installerade `versionCode` utgör golvet för "from"-versionen), self-heal vid boot av en inaktuell downgrade-plan |
| 6 | ersatt: self-heal vid boot av en inaktuell journal med `target <= 0` (baseline 0 som en borttagen stub lämnade driver inte längre någon UI- eller boot-åtgärd) |
| 5 | ersatt: engine-sidig exkludering av tillitsankaret (`vdlu/`-katalogen ignoreras även om ett flöde bär den), tak på 128 MiB per fil / 2 MiB för manifestet |
| 4 | ersatt: `key_id`-allowlist, avvisning av sökväg med dot-segment/avslutande-snedstreck, storleksgränser, lock vid check-tid |
| <= 3 | stöds inte: om-vendora den aktuella engine |

Varje ändring av engine-verifiering eller apply-logik höjer `ENGINE_VERSION`.

---

## Kärnidén: fail-closed, innan något händer

`validate_plan()` körs inuti `check`/diff-fasen, **innan** någon hämtning och **innan** någon tillämpning. Den går igenom varje post i det planerade filträdet och varje post i `delete[]`, och om en enda post är felformad **förkastar den hela manifestet** och transaktionen startar aldrig. Det finns inget partiellt godtagande, inget "hoppa över den dåliga och tillämpa resten". Ett dåligt fält förgiftar hela satsen, med flit.

Ett manifest godtas bara om **alla** dessa gäller för **varje** post:

| Fält | Regel | Varför |
|---|---|---|
| `path` | inte absolut, ingen `..`-komponent, ingen `.`-komponent, inget inledande `./`, inget inbäddat `/./`, inget avslutande snedstreck, inget kontrolltecken (tabb / radbrytning) | en sökväg måste stanna inuti `MODULE_DIR`, en absolut sökväg eller en med `..` är skriv-var-som-helst |
| `sha256` | matchar `^[0-9a-f]{64}$` exakt | en icke-hex-sha skulle annars interpoleras in i en skalsökväg, det är innehållsadressen, så den måste vara en ren hex-digest och inget annat |
| `mode` | endast oktalt (`[0-7]`) | en lägessträng blir ett `chmod`-argument |
| `size` | endast siffror, och `<=` motorns storlekstak | begränsar nedladdningen och dekomprimeringen |
| `class` | exakt `live`, `soft` eller `reboot` | klassen avgör om en fil tillämpas i realtid eller förbereds för omstart |
| `enc` | exakt `raw` eller `gz` | kodningen avgör om blobben gunzippas |
| `delete[]`-poster | samma sökvägsregler som ovan | en `delete[]`-post driver en borttagning, en okontrollerad `..` skulle vara `rm` utanför trädet |

Eftersom detta körs först kan ett förgiftat manifest aldrig skriva utanför modulen, aldrig ta bort utanför modulen, och aldrig injicera ett icke-hex-token in i en kommandorad.

### Manifestvärden vidrör aldrig ett skal

Regelns andra hälft: även efter att ett värde klarat valideringen interpoleras det aldrig in i `sh`, och matas aldrig till `awk system()`. Check-kommandot skrevs avsiktligt om för att inte innehålla något `system()`-anrop. Innehållsadressering gör resten av arbetet: en blob hämtas efter sin `sha256`, skrivs till en cachesökväg namngiven av samma `sha256`, och de nedladdade byten omhashas och jämförs innan något tillämpas. Ett värde som inte är en ren 64-hex-digest kommer aldrig så långt, eftersom `validate_plan()` redan förkastade det.

### En andra försvarslinje vid tillämpningstid

`validate_plan()` blockerar `..` **lexikalt**, men en redan befintlig symlänk inuti trädet kan ändå omdirigera en skrivning. Så vid tillämpningstid löser `contained()` den verkliga målsökvägen och bekräftar att den sitter under modulbasen, och faller stängt när den inte kan lösas. Skrivningar är atomära (skriv till ett temporärt namn, gör sedan `rename` över målet) och varje överskrivning säkerhetskopieras till `rollback/` först. En misslyckad säkerhetskopia avbryter tillämpningen i stället för att skriva över utan skyddsnät.

---

## De två profilerna

VDLU körs i en av två förtroendeprofiler, satt av `profile=` i konfigurationen.

### `hardened` (den publika standarden)

- **Signatur är obligatorisk.** Manifestet måste bära en giltig ed25519-signatur från en nyckel i nyckelringen på enheten, annars avbryts transaktionen.
- **Nedgradering är blockerad.** Ett manifest vars `version` är lägre än den installerade versionen vägras. En angripare kan inte rulla tillbaka dig till ett känt sårbart bygge.
- Detta är profilen för varje modul som distribueras till allmänheten över `https://`.

### `trusted` (privat, SSH-förberedd källa)

- Signaturverifiering är **efter bästa förmåga**: källan är ett privat `file://`- eller SSH-förberett flöde du kontrollerar, så en saknad eller overifierbar signatur avbryter inte hårt.
- **Men varje blobs `sha256` kontrolleras ändå, alltid.** `trusted` slappnar av *vem som signerade manifestet*, aldrig *huruvida byten matchar planen*. Innehållsintegritet är icke förhandlingsbart i båda profilerna.

---

## Fail-closed genom inversion

Detta är den subtila delen, och det är den del de flesta system får fel.

`trusted` är den **enda** strängen som väljer in slappnad verifiering. Motorn testar inte "är detta `hardened`?" Den testar "är detta **inte** `trusted`?":

```sh
prof=$(cfg profile hardened | tr -d '[:space:]')
...
if [ "$prof" != trusted ]; then
    # signature mandatory
fi
```

Så **allt** annat än det bokstavliga `trusted` löser till hardened-beteende:

- raden saknas helt -> hardened
- ett stavfel som `hardend` -> hardened
- `trusted ` med ett avslutande blanksteg, eller ett `\r` från CRLF -> hardened
- `Trusted` med fel skiftläge -> hardened
- ett MITM-förvanskat värde -> hardened

En tidigare version lät en *saknad* rad falla till hardened, vilket ändå lämnade ett korrumperat *värde* att falla igenom till den öppna vägen. Det var en fail-open: en förvanskad profilsträng kunde tyst godta ett osignerat manifest, och ett osignerat manifest betyder en angriparlevererad `.so` inbytt under MITM, vilket är fjärrkörning av kod på root-nivå. Inversionen stänger det. Det enda sättet att få slappnad verifiering är att stava `trusted` exakt, och även då kontrolleras blob-hasharna. Motorn är aldrig ett stavfel från att godta osignerad kod. (`tr -d` avlägsnar strökande blanksteg så att ett legitimt `trusted` med slarvig blanksteg inte felaktigt förkastas, utan att återöppna hålet.)

**Detta test är bärande. Det måste förbli `!= trusted` och aldrig bli `== hardened`.**

---

## Manifestet är bundet till modulen

En enda release-nyckel signerar många moduler. Så ett manifest som är giltigt signerat, för en *annan* modul, skulle i princip kunna serveras till denna (en flödesfelkonfiguration, ett källbyte eller en MITM-omdirigering) och dess signatur skulle checka ut.

VDLU stänger detta med en bindning: det signerade `module`-fältet inuti manifestet måste vara lika med denna installations `MODID`, annars förkastas manifestet som ett flöde mellan moduler. Eftersom `module` är inuti den signerade kanoniska formen kan en angripare inte ändra det utan att bryta signaturen. Ett giltigt signerat flöde för modul B kan helt enkelt inte tillämpas på modul A.

---

## Den slimmade verifieraren på enheten

Verifiering på enheten använder **ed25519-mini**, en pytteliten enbart-verifiera-kontrollerare byggd på TweetNaCl (public domain). Det finns **inget `openssl` på enheten**.

- Nyckelringsposten är den **råa 32-byte publika nyckeln**, lagrad som `keyring/<key_id>.pub`. (Den publika PEM-nyckeln är endast en PC-sidans artefakt. Att kopiera en PEM in i enhetens nyckelring bryter verifieringen, eftersom verifieraren förväntar sig exakt 32 råa byte.)
- `vdlu-verify <manifest.json> <keyring_dir>` rekonstruerar den kanoniska formen (manifesttexten med `sig`-fältet borttaget, kompakt, sorterade nycklar), hashar den till det 64-tecken-hex-meddelande signaturen täcker, avkodar base64-signaturen, kontrollerar att den är 64 byte, och frågar `ed25519-mini <pub32> <msg> <sig64>` om ett utlåtande. rc 0 = giltig, allt annat = avslag.
- Det finns en binär per ABI (arm64-v8a, armeabi-v7a, x86, x86_64), bara länkad mot bionic, med en `PROVENANCE.json` som fastställer de exakta TweetNaCl-källorna, wrapper-hashen och byggflaggorna, så att det som körs som root är granskningsbart.
- `key_id` från manifestet saneras självt (inget `/`, inget `..`, inget citattecken) innan det används för att välja en nyckelringsfil, så det kan inte ta sig ut ur nyckelringskatalogen.

### Nyckelringen är flash-only, verifiera-inte-kopiera, stabil

Nyckelringen levereras inuti modulen vid flashtid och skrivs inte om av uppdateringsmotorn. Vid återinbäddning är regeln **verifiera, kopiera inte**: nyckelringen ändras bara vid en avsiktlig nyckelrotation, aldrig som en bieffekt av en uppdatering.

### Nyckelrotation gör inte äldre installationer obrukbara

När en signeringsnyckel roteras levererar nyckelringen **både den aktuella och den föregående råa publika nyckeln**. Verifieraren väljer nyckelfilen efter manifestets `key_id`, så ett flöde som fortfarande är signerat av den gamla nyckeln verifieras mot den gamla pubnyckeln, och ett flöde signerat av den nya nyckeln verifieras mot den nya. En enhet som inte har uppdaterat förbi rotationen fortsätter fungera. Inget blir strandat.

---

## Tillåtlistan för moduluppdaterings-key_id

Nyckelrotation betyder redan att nyckelringen legitimt kan hålla mer än en nyckel, och en modul kan hålla fler än en av ett andra skäl: den kan leverera en nyckel med lägre förtroende som signerar ett *annat* flöde. Fingeravtrycksflödet är precis det fallet. En modul kan bära en smal nyckel vars enda uppgift är att signera ett fingeravtrycksflöde, sittande i samma nyckelring precis bredvid release-nyckeln som signerar själva modulen.

Det väcker en fråga som rotationsberättelsen ensam inte besvarar: när väl två nycklar bor i nyckelringen, *vilken* av dem får signera en **moduluppdatering**? En moduluppdatering är det mäktigaste ett manifest kan begära, eftersom den skriver om filer som enheten kör som root. Verifieraren brukade välja pubnyckeln som manifestets `key_id` namnger och acceptera vilken nyckel som helst som råkade finnas i nyckelringen. Så fingeravtrycksflödets nyckel med lägre förtroende kunde, om den läckte, signera ett moduluppdateringsmanifest och enheten skulle hedra det. Det är en förbigång av förtroenderoten: en nyckel avsedd för en enda smal uppgift kunde driva en full flashless root-uppdatering.

Fixet nålar fast det accepterade moduluppdaterings-`key_id` till en fail-closed **tillåtlista**, kontrollerad **innan** pubnyckeln ens väljs. Konfigurationsnyckeln är `key_id`, och motorn löser upp den så här:

- **En nyckelring med en enda nyckel nålar automatiskt fast den nyckeln.** Det vanliga fallet behöver ingen konfiguration alls: om nyckelringen håller exakt en nyckel *är* den nyckeln tillåtlistan, och inget annat kan signera en moduluppdatering.
- **En nyckelring med flera nycklar måste sätta `key_id`.** I samma stund en andra nyckel dyker upp vägrar motorn gissa. Den fallerar stängt med "multiple keys in keyring; config must pin key_id" tills konfigurationen namnger nyckeln (eller nycklarna, kommaseparerade under ett rotationsfönster) som får signera moduluppdateringar.

Eftersom kontrollen körs innan pubnyckelvalet, förkastas ett manifest som namnger en nyckel som finns men inte är tillåtlistad utan att verifieraren någonsin laddar den nyckeln. Den upplösta mängden speglas in i `vdlu-verify` genom `VDLU_KEYID_ALLOW`, så den slimmade kontrollen på enheten tvingar samma fastnålning och de två kan inte vara oense. Detta gäller i **båda** profilerna: `hardened` och `trusted` konsulterar båda tillåtlistan, eftersom tillåtlistan avgör *vilken nyckel* som är en giltig moduluppdateringsrot, inte *om* en signatur krävs.

Fingeravtrycksflödet behåller sin egen separata fastnålade förtroenderot, `FEED_KEY_ID`. Det är en distinkt rot med en distinkt uppgift, aldrig nåbar genom moduluppdateringsvägen ovan, så att nåla fast moduluppdateringstillåtlistan rör den inte och en läckt flödesnyckel kan fortfarande inte signera en moduluppdatering. Denna ändring höjde `ENGINE_VERSION` till 4.

---

## Den engine-sidiga exkluderingen av förtroendeankaret

Allowlisten ovan avgör *vilken* nyckel som får signera en moduluppdatering. En senare ändring (`ENGINE_VERSION` 5) stänger den angränsande risken från andra hållet: vad ett giltigt signerat flöde ens får röra. Ett publicerat flöde bär hela modulträdet, och det trädet inkluderar modulens egen `vdlu/`-katalog: engine, `vdlu-verify`-shimmen, `verify/`-binärerna, nyckelringen och konfigurationen. Dessa är förtroendeankaret. Om en uppdatering kunde skriva om dem skulle en enda läckt signeringsnyckel kunna leverera en ny verifierare eller en ny nyckelring och bevara root på obestämd tid.

Så engine **ignorerar** varje `vdlu/`-sökväg i en hämtad plan. Den hämtar, tillämpar eller raderar dem aldrig, även när manifestet listar dem, och den avvisar inte heller manifestet: resten av modulen uppdateras ändå normalt, och endast `vdlu/`-sökvägarna släpps tyst. Förtroendeankaret kan ändras **endast** genom en fullständig signerad om-flash av modul-zippen, aldrig över nätet. Detta kompletterar producent-sidans exkludering i `vdlu-pack` (som håller de sökvägarna borta från flödet från första början) med en andra, oberoende vakt på enheten. Samma ändring sänkte också hardening-taken till **128 MiB per fil** och **2 MiB per manifest**. Rapporterad av Solomag (VD-Modules#1).

---

## Vad verktygsmanifestet stänger

Den slimmade hämtningsstartaren laddar ner en statisk `curl` vid första användningen för moduler som inte levererar sin egen. Eftersom den binären körs som root är dess egen manifestsignatur (ed25519-mini) och dess hash **obligatoriska i varje profil**, inklusive `trusted`, innan den någonsin installeras eller körs. Webviewen är bara transport. Förtroende kommer från signatur- och hash-kontrollen på enheten, aldrig från det faktum att en nedladdning lyckades.

---

## Vad en angripare INTE kan göra

Även med ägande av flödet, eller sittande på tråden som en full MITM, kan en angripare inte:

- **Skriva utanför modulen.** Absoluta sökvägar, `..`, `.`, kontrolltecken och avslutande snedstreck förkastas alla innan någon tillämpning, och symlänkomdirigering fångas igen vid tillämpningstid.
- **Ta bort utanför modulen.** `delete[]`-poster klarar samma sökvägsvalidering.
- **Injicera ett kommando.** Inget manifestvärde interpoleras in i ett skal eller `awk system()`. `sha256` måste vara ren 64-hex eller så förkastas hela manifestet.
- **Skicka osignerad kod till en publik installation.** `hardened` gör signaturen obligatorisk, och profilen är fail-closed genom inversion, så inget stavfel eller förvanskat värde nedgraderar det.
- **Signera en moduluppdatering med en nyckel med lägre förtroende.** Moduluppdateringens `key_id` är fastnålat till en fail-closed-tillåtlista, kontrollerad innan pubnyckeln väljs, så en läckt fingeravtrycksflödesnyckel som delar nyckelringen kan inte signera en full root-uppdatering.
- **Servera en annan moduls signerade flöde här.** Det signerade `module`-fältet måste vara lika med detta `MODID`.
- **Rulla tillbaka dig.** Nedgradering är blockerad i alla profiler.
- **Korrumpera en blob oupptäckt.** Varje nedladdad blob omhashas mot manifestets `sha256` i båda profilerna. En avvikelse efter tre försök avbryter fasen utan att något tillämpas.
- **Byta in en falsk root-hämtare.** Den startade `curl` är signatur- och hash-kontrollerad innan den installeras eller körs, i varje profil.
- **Halvtillämpa en korrumperad uppdatering.** Transaktionen når bara `DONE` när en omhashning av allt stämmer. En misslyckad tillämpning rullar tillbaka i stället för att skriva över utan en säkerhetskopia.

---

Se även: [[Feed Format]] för manifestschemat, [[Engine]] för transaktionen dessa kontroller lever i, och [[Architecture]] för helhetsbilden.
