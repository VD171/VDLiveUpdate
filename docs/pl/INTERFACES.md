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

> **Languages:** [English](../INTERFACES.md) · [العربية](../ar/INTERFACES.md) · [Čeština](../cs/INTERFACES.md) · [Deutsch](../de/INTERFACES.md) · [Español](../es/INTERFACES.md) · [فارسی](../fa/INTERFACES.md) · [Français](../fr/INTERFACES.md) · [हिन्दी](../hi/INTERFACES.md) · [Bahasa Indonesia](../id/INTERFACES.md) · [Italiano](../it/INTERFACES.md) · [日本語](../ja/INTERFACES.md) · [한국어](../ko/INTERFACES.md) · [Nederlands](../nl/INTERFACES.md) · Polski · [Português](../pt/INTERFACES.md) · [Русский](../ru/INTERFACES.md) · [Svenska](../sv/INTERFACES.md) · [ไทย](../th/INTERFACES.md) · [Türkçe](../tr/INTERFACES.md) · [Українська](../uk/INTERFACES.md) · [Tiếng Việt](../vi/INTERFACES.md) · [中文](../zh/INTERFACES.md)

---

# VDLU: Kontrakt interfejsu (szew między komponentami)

**Prawo zbieżności:** każdy komponent jest zgodny z tym plikiem. Części muszą **do siebie
pasować**. Sygnatury CLI, nazwy plików i klucze JSON poniżej są **niezmienne** (zmiana oznacza najpierw
uzgodnienie tutaj).

Zasady odziedziczone z repozytoriów: **czysty POSIX sh** na urządzeniu (bez bashizmów, działa z
toybox/busybox + `sha256sum`/`gzip`/`base64`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c` z toybox + pobranym `curl` + wbudowanym `ed25519-mini`,
oszczędnie, bez pakietu binariów), **zero zbędnych komentarzy**, **zawsze release**, **rygor przy awarii**
(wznawialna transakcja, nic fałszywie "ukończone", nic nie stracone), **nic nie poluzowane**.

---

## 1. Układ stanu (Tier-2, poza katalogiem modułu)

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
`cancelled:true` w journal = engine zatrzymał się na anulowaniu (stan nieterminalny, wznawialny, `error`
pozostaje null).

Engine wendorowany w module: `$MODULE_DIR/vdlu/update.sh` (+ `vdlu-verify`). `$MODULE_DIR =
/data/adb/modules/<module>`. Engine otrzymuje przez env: `VDLU_DIR`, `MODULE_DIR`, `MODID`.

## 2. CLI engine (komponent ENGINE)

`sh update.sh <cmd>`: rc 0 = ok, !=0 = błąd (stderr zawiera powód). `check` zawsze zwraca 0, a sprawdzenie, którego nie dało się wykonać, wypisuje `{"ok":false,"error":"busy|offline|check_failed"}`:

| cmd | robi |
|---|---|
| `check` | DIFF: pobiera manifest, porównuje, wypisuje jednowierszowy JSON `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}`, nic nie zmienia. Urządzenie PRZED feedem (downgrade zablokowany) = stan ŁAGODNY: `{"update":false,"ahead":true,"from":N,"to":M}` + rc0 (nigdy "check failed"). rc do_diff: 2 fetch/parse, 3 verify/meta, 4 ahead, 5 ta sama wersja, 6 plan niezapisany, 7 nie można odczytać zainstalowanej wersji |
| `run` | pełny cykl: DIFF→FETCH→APPLY→COMMIT, honoruje `cancel`, zapisuje postęp do `journal.json`, stosuje LIVE, przygotowuje REBOOT-hard |
| `resume` | wznawia transakcję `journal.json` od bieżącej fazy (idempotentnie) |
| `boot` | tryb pre-zygote: `resume` + wykonuje SWAP plików `staged/*.vdlu-new` (stosuje `.so`), zamyka `PENDING_REBOOT`→`DONE` |
| `status` | wypisuje `journal.json` (lub `{"state":"idle"}`) |
| `cancel` | tworzy `$VDLU_DIR/cancel` (trwający `run` zatrzymuje się w następnym bezpiecznym punkcie) |

Źródło blobów/manifestu: `source` z config. `<source>` + `/manifest.json`, `/blobs/<sha>`, `/blobs/<sha>.gz`.
`source` zaczyna się od `https://` (statyczny curl pobierany, TLS) lub `file://` (lokalny staging).

## 3. manifest.json (wytwarzany przez PRODUCER, konsumowany przez ENGINE)

```json
{ "schema":1, "module":"<id>", "version":<int>, "version_name":"<str>", "built":"<ISO8601>",
  "engine_min":5, "key_id":"<str>", "channel":"stable",
  "files":[ {"path":"webroot/index.html","sha256":"<hex64>","size":<int>,"mode":"0644","enc":"raw|gz","class":"live|soft|reboot"} ],
  "delete":["<path>"], "sig":"<base64>" }
```

- `files[]` = KOMPLETNE drzewo docelowe. `class`: `live` (webroot/bin/lib/confs/skrypty-na-żądanie/module.prop) ·
  `soft` (service.sh/post-fs-data.sh/boot-completed.sh) · `reboot` (`zygisk/**/*.so`, `system/**`, `*.rule`).
  Domyślnie wg path, nigdy nie obniża `reboot`→`live`.
- `enc`: `gz` (gzip `-9 -n`, deterministyczny, gunzip z toybox na urządzeniu) tylko gdy dobrze się kompresuje ORAZ
  rozmiar jest znaczący, `sha256` jest ZAWSZE z treści oryginalnej.
- `sig`: podpis manifestu kanonicznego BEZ pola `sig` (§6).
- **Wykluczenie kotwicy zaufania (po stronie engine, VDLU#2):** engine ODRZUCA z planu każdą ścieżkę `files[]`/`delete[]` pod `vdlu/` (własne `update.sh`/`vdlu-verify`/`verify/*`/`keyring/*`/config), nigdy nie pobieraną, stosowaną ani usuwaną, nawet jeśli podpisany feed je niesie. Kotwica zaufania na urządzeniu zmienia się tylko przez pełny podpisany re-flash, nie po kablu, `vdlu-pack` wyklucza `vdlu/` także po stronie producera, więc to druga, po stronie engine, straż przeciw wyciekłemu kluczowi podpisującemu.
- **Redukcja planu według ABI (po stronie engine, VDLU#3):** feed jest pakowany z zipa universal-full (wszystkie 4 ABI, `arm64-v8a`/`armeabi-v7a`/`x86`/`x86_64`), ale `customize.sh` przycina każdą instalację do JEDYNEGO ABI używanego przez urządzenie. Engine wykrywa to jedno ABI na urządzeniu (to, którego `bin/<abi>`, `vdlu/verify/<abi>`, `verify/<abi>`, `lib/<abi>` lub `zygisk/<abi>.so` istnieje w `MODULE_DIR`, a w przeciwnym razie `getprop ro.product.cpu.abi`) i ODRZUCA z planu każdą ścieżkę z segmentem znanego ABI, które NIE jest ABI urządzenia, dzięki czemu instalacja przycięta do jednego ABI nie jest spychana z powrotem do drzewa universal-full (~255 MiB). ⛔ **HARD: to wyłącznie REDUKCJA planu (nigdy nie dodaje ani nie zmienia ścieżki) i działa PO `validate_plan`, więc kontrole bezpieczeństwa zawsze widzą PEŁNY manifest**. Nie może ukryć złośliwej aktualizacji plików dla ABI urządzenia ani plików niezależnych od ABI. **Fail-SAFE:** jeśli ABI nie da się wykryć, nic nie jest odrzucane (zachowanie jak wcześniej). Feed nadal jest pakowany jako universal-full (bez zmian w `vdlu-pack`).
  Druga ABI, którą urządzenie także uruchamia (`ro.product.cpu.abilist`), pozostaje w planie tylko w `zygisk/`, skąd system ładuje bibliotekę do każdej aplikacji, więc 32-bitowa biblioteka Zygisk obok 64-bitowej również jest aktualizowana.

**`.zip` lite i per ABI (`vdlu/omit`).** Feed jest pakowany z pełnego drzewa. `.zip`, który celowo pomija pliki, zawiera `vdlu/omit`, po jednej ścieżce lub wzorcu powłoki w wierszu (`#` rozpoczyna komentarz). Aktualizacja przez feed pomija wymienione pliki, których nie ma na urządzeniu, aktualizuje te, które są, i zachowuje zainstalowany `updateJson` w `module.prop`. Pusta lista lub lista z samymi komentarzami zachowuje tylko `updateJson`. Jak wszystko w `vdlu/`, zmienia się wyłącznie przez flash, a `vdlu-pack` nigdy nie umieszcza jej w feedzie.

## 4. journal.json (ENGINE zapisuje, WEBUI czyta, kontrakt postępu)

```json
{ "schema":1, "module":"<id>", "target":<version>, "from":<version>,
  "phase":"diff|fetch|apply|commit", "state":"DIFFING|PLANNED|FETCHING|FETCHED|APPLYING|APPLIED_LIVE|PENDING_REBOOT|DONE|ERROR|DEFERRED",
  "total":<int>, "done":<int>, "current":"<path>", "bytes":<int>, "reboot_pending":bool,
  "cancelled":bool, "error":"<str|null>", "updated":"<ISO8601>",
  "items":[ {"path":"<p>","sha256":"<h>","class":"<c>","st":"pending|fetched|applied|staged|skipped"} ] }
```

Maszyna stanów (stała kolejność): `DIFFING→PLANNED→FETCHING→FETCHED→APPLYING→APPLIED_LIVE→(PENDING_REBOOT|DONE)`.
`DONE` dopiero gdy ponowny hash WSZYSTKIEGO się zgadza. Zaprzygotowany REBOOT-hard ⇒ `PENDING_REBOOT` (nie
`DONE`). Wyjścia z fazy `fetch`: `ERROR` (twarda awaria) lub `DEFERRED` (net_policy zablokował pobieranie,
łagodne/wznawialne, nie błąd). `DEFERRED` kończy też przebieg, gdy moduł jest zajęty (`current` = `module busy`) albo jego `.zip` czeka na
ponowne uruchomienie (`current` = `zip waiting for the reboot`).

Każdy `run`/`resume` kończy się stanem końcowym, nawet jeśli zatrzyma się już na etapie diff: `ERROR` (`error` to `offline` albo powód) lub `DONE` z `phase:"diff"`, gdy nie było nic do zastosowania. Zajęty moduł (`apply_busy_file`) kończy w `DEFERRED`.

## 5. config (key=value, jeden na wiersz, edytowalny w WEBUI)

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

**Boot retry (offline), CIERPLIWY, bezpieczny dla baterii:** tylko przy `boot` (nigdy przy check/auto-open).
Jeśli fetch manifestu zawiedzie z powodu SIECI (`fetch_offline` klasyfikuje wg kodu wyjścia fetchera), czeka i
ponawia aż do sukcesu LUB wyczerpania `boot_retry_minutes` czasu CZUWANIA. Projekt, który **nic nie trzyma i nie
rozładowuje**:
- **Zero wakelock:** między próbami to `sleep`, który zamarza w deep-sleep → urządzenie śpi normalnie
  (~zero baterii), retry pauzuje i wznawia się, gdy urządzenie już nie śpi.
- **Zero trzymanego locka:** `acquire_lock_try`+release MIĘDZY próbami (nie trzyma locka podczas oczekiwania) →
  `run`/ręczny check nigdy nie blokują, jeśli ręczny run zaprzygotowuje TARGET w międzyczasie, boot się odracza.
- **Nie budzi radia na darmo:** sonda `net_allowed` (przez `net_type`/`ip route get`, kernelowe wyszukiwanie
  trasy respektujące policy-routing Androida, bez pakietu) bramkuje każdą próbę, więc wydaje fetch dopiero gdy sieć się pojawi.
- NIGDY nie ponawia awarii deterministycznej (manifest/sig/downgrade). `--connect-timeout 15` na fetch (nie
  zawiesza się na captive portal). `boot` kończy swap `.so` przed zygote (hook czeka na niego do 6 s), więc przy
  `boot_retry_minutes>0`, źródle http i braku sieci engine ponawia próby w tle przez maksymalnie ten czas, a
  rozruch urządzenia na to nie czeka.
- ⛔ **TWARDE: włączenie `boot_retry_minutes>0` wymaga CIERPLIWEGO engine** (tego z
  `net_allowed`+`acquire_lock_try`). POPRZEDNI boot-retry (trzyma lock przez całe okno +
  ponawia ślepy curl offline) **ROZŁADOWUJE baterię/budzi radio**. Włączenie retry w starym engine to samobój.
  Przy włączaniu wendoruj bieżący engine.

**`net_policy` (any|wifi|mobile):** bramkuje **POBIERANIE** wg typu sieci. `net_type()` klasyfikuje egress
`ip route get` (interfejs komórkowy `rmnet`/`ccmni` = mobile, wszystko inne = wifi, a clat `v4-<iface>` liczy się jako jego interfejs bazowy, wyszukiwanie w jądrze,
bez pakietu). `net_allowed()` porównuje z `net_policy` i bramkuje `do_fetch` (bloby) + sondę cierpliwego
boot-retry. **Sprawdzenie manifestu nie jest ograniczane** (malutkie → UI zgłasza aktualizację w każdej sieci);
tylko pobieranie czeka na dozwoloną sieć. Pobieranie w niedozwolonej sieci = stan **`DEFERRED`** w journal (NIE
ERROR, łagodny niebieski INFO-toast "oczekiwanie na sieć X", plan/target trwają, wznawia się przy następnym
check/boot w właściwej sieci). `net_policy` **zastępuje** `allow_metered` (który nigdy nie był konsumowany).
(`file://` nigdy nie jest bramkowany).

## 6. Podpis (PRODUCER podpisuje na PC przez openssl, ENGINE weryfikuje na urządzeniu przez ed25519-mini)

- Kanonikalizacja: manifest BEZ `sig`, klucze posortowane, kompaktowy JSON (bez zbędnych spacji), UTF-8.
  To, co podpisywane/weryfikowane = hex `sha256` tej formy kanonicznej (daje determinizm między narzędziami).
- `producer/vdlu-sign <manifest.json> <privkey.pem> <key_id>` → wstrzykuje `key_id` + `sig` (base64 podpisu ed25519 kanonicznego sha256) do manifestu, in place.
- `engine/vdlu-verify <manifest.json> <keyring_dir>` → rc 0 jeśli `sig` zgadza się z pubkey `<key_id>.pub` w
  keyring (SLIM: pubkey **RAW 32 bajty**). Wewnętrznie, bez openssl: `sha256sum`/`base64 -d` z toybox + wbudowany
  binary `ed25519-mini` (CLI `ed25519-mini <pub32> <msg> <sig64>`, rc 0=ważny/1=nieważny/2=użycie).
  rc!=0 = odrzuć. **`profile=hardened` ⇒ verify obowiązkowy, awaria = przerwanie.**
  `profile=trusted` ⇒ verify jest best-effort (źródło już zaufane przez SSH), ale hash każdego bloba jest ZAWSZE sprawdzany.
- **Allowlist klucza module-update (fail-closed, przed wyborem pubkey):** `key_id` manifestu musi być akceptowanym kluczem MODULE-UPDATE, zanim zostanie wybrany `<key_id>.pub`. `key_id` z configu (§5) to ta allowlist. Keyring może NIEŚĆ także klucz niższego zaufania (np. klucz fingerprint-feedu, zautomatyzowany, inne konto), bez allowlisty manifest podpisany tym kluczem zweryfikowałby się i w razie wycieku zastosował pełną flashless aktualizację root. `verify_manifest` wymusza to w OBU profiles i przekazuje rozwiązany zbiór do `vdlu-verify` przez env `VDLU_KEYID_ALLOW` (aby samodzielny weryfikator się zgadzał). Nieustawione jest domyślnie bezpieczne (keyring z jednym kluczem: tylko ten klucz, keyring wielokluczowy: odrzucony, dopóki `key_id` nie zostanie przypięte). Korzeń zaufania fingerprint-feedu to ODDZIELNA ścieżka z własnym przypiętym kluczem i nie jest dotknięty.
- `producer/vdlu-keygen <id> <out>` → generuje `<id>.pem` (priv) + `<id>.pub` (PEM, dla toolingu na PC) +
  `<id>.pub.raw` (**RAW 32B** = `<id>.pub` oszczędnego keyring na urządzeniu). openssl `genpkey -algorithm ed25519`.

## 7. Blob: weryfikacja (ENGINE)

Pobiera `<source>/blobs/<sha>` (lub `.gz` jeśli `enc=gz`), zapisuje `.part`, jeśli `gz` rozpakowuje (`gunzip`),
sprawdza `sha256sum` == `sha256` manifestu, zgodność → atomowy `mv` do `$VDLU_DIR/blobs/<sha>`. 3 awarie na
tym samym blobie = przerywa fazę (nic nie zastosowane). Blob już w `$VDLU_DIR/blobs/<sha>` z poprawnym hashem =
pomija pobieranie.

## 8. APPLY wg klasy (ENGINE)

- `live`/`soft`: kopia zapasowa `rollback/<v>/<path>` → zapisuje `$MODULE_DIR/<path>.vdlu-tmp` z bloba → `chmod mode` →
  atomowy `rename` na cel. Już na hashu docelowym = pomiń. (W wariancie Zygisk zapis idzie do zamontowanego
  katalogu = scalanie per plik, nigdy `rm -rf` katalogu.)
- `reboot`: materializuje do `$VDLU_DIR/staged/<path>.vdlu-new` (NIE dotyka żywego). Swap przy `boot`.
- `delete[]`: kopia zapasowa → usunięcie. Tylko pliki i dowiązania: katalog jest zachowywany, bo może zawierać pliki użytkownika.

## 9. WEBUI ↔ ENGINE (komponent WEBUI)

- Wyzwala: `ksu.exec("sh $MODULE_DIR/vdlu/update.sh run")` (background).
- Postęp: lekki poll `ksu.exec("cat $VDLU_DIR/journal.json")` co ~1s, renderuje `{phase,state,total,done,current,bytes}`.
- Żywotność: journal nieobecny przez 8 ticków ⇒ "brak odpowiedzi". Journal ZAMROŻONY (te same wartości) przez 20 ticków (5 ticków w stanie `DIFFING`) ⇒ sprawdza `lock.d` i jego pid: żywy = kontynuuje (wolny fetch 1 bloba), martwy = błąd + Resume. Bez tego run, który zginął w środku fetcha, zamroziłby toast na "aktualizowanie". Journal pozostawiony przez POPRZEDNI run nie jest odpowiedzią na nowy: polecenie uruchamiające go zwraca, a poll ignoruje go, dopóki się nie zmieni albo dopóki engine nie przestanie działać.
- Cancel: `ksu.exec("touch $VDLU_DIR/cancel")`. Polecenie uruchamiające najpierw usuwa pozostałe wcześniejsze żądanie, a engine czyści je po zakończeniu transakcji.
- Config: czyta/zapisuje `$VDLU_DIR/config` (key=value) w zakładce "Updates". Jeden zapis naraz, każdy na podstawie świeżego odczytu i zatwierdzany przez rename, a nigdy wtedy, gdy ten odczyt się nie powiódł. Komentarze i nieznane klucze zostają zachowane.
- Toast: pasek + `phase done/total · current`, przy zakończeniu z `reboot_pending` ⇒ trwały baner "zrestartuj, aby aktywować .so".
- Pasek aktualizacji (baner restartu): można go zamknąć przyciskiem "x", a zamknięcie jest zapamiętywane po stronie WebUI (localStorage, osobno dla modułu, z wersją docelową jako kluczem), więc przetrwa ponowne uruchomienie WebUI. PÓŹNIEJSZA wersja pokazuje pasek ponownie. Przełącznik konfiguracji `silent_update` (panel Updates) całkowicie ukrywa pasek, ale aktualizacja i tak jest stosowana.
- Auto-open (`auto_on_webui_open=1`): najpierw robi CICHY `check()` (bez toasta postępu), wyzwala `run`+trwały toast tylko jeśli `update && fetch>0`. Aktualne/przed/nic-nowego = wynik inline w panelu, zero resztkowego toasta. Nienachalne jak ręczny przycisk (toast pojawia się tylko przy realnym pobieraniu). Bootstrap curl jest jednorazowy.

## 10. Wdrożenie w module hosta (ADOPTION): podłączenia po stronie wdrażającego

Wendorowanie VDLU do modułu to zestaw snippetów do skopiowania i wklejenia, a nie działający komponent.
[`docs/QUICKSTART.md`](QUICKSTART.md) to lista kontrolna krok po kroku, która obejmuje:
- hook `auto_on_reboot` w `post-fs-data`/`service.sh` (pre-zygote → `update.sh boot`) i `auto_on_webui_open`.
- domyślne `config` + wbudowany keyring + wendoring (`<module>/vdlu/`).
- podłączenie panelu WebUI oraz kroki po stronie wydania: `vdlu-pack` + `vdlu-sign` + `baseline.json`.

## 11. Pobrany toolchain + baseline (SLIM, Podejście B)

**Układ w module (zip):** `vdlu/{update.sh, vdlu-verify, config.default, keyring/<id>.pub (RAW 32B),
verify/<abi>/ed25519-mini, baseline.json}`. **BRAK** `bin/` (openssl/curl/zstd). `customize.sh` może przyciąć
`verify/` do ABI urządzenia (`vdlu-verify` znajduje mini w `<dir>/ed25519-mini` LUB `<dir>/verify/<abi>/ed25519-mini`).

**ed25519-mini** (wbudowany binary, tylko-verify): `ed25519-mini <pubkey32> <msg> <sig64>` → rc 0=ważny,
1=nieważny, 2=użycie/IO. msg = dokładne podpisane bajty (NIE re-hashuje). TweetNaCl PD, jeden binary na ABI, zlinkowany tylko z bionic, PROVENANCE.

**tools-feed** (tylko profil public/https): serwowany pod `<tools_source>` (domyślnie wywiedziony: zamienia
ostatni segment `source` na `vdlu-tools`, np. `https://<user>.github.io/<repo>/vdlu-tools`). Zawiera:
- `tools-manifest.json`: PODPISANY manifest `vdlu-pack` nad drzewem `<abi>/curl`, przypinający `sha256`
  każdego curl (ten sam klucz `release-2026`).
- `<abi>/curl`: SUROWY **statyczny** curl (samodzielny, ~1.5MB, curl 8.24.0 + mbedTLS, API 26). 🪤 mbedTLS NIE
  niesie bundla CA: `fetch_url` przekazuje `--capath` (autowykrywanie trust store Androida: `/system/etc/security/cacerts`
  → APEX conscrypt, `ca_path` nadpisuje). Bez capath = błąd 60. Integralność to ed25519, sprawdzanie certyfikatu to obrona w głąb.

**install-tool** (ENGINE): `update.sh install-tool <abi>` czyta `$VDLU_DIR/.work/{tools-manifest.json, tool.<abi>}`
(WEBUI pobiera go przez `fetch()` i zapisuje tam), **weryfikuje podpis tools-manifest (ed25519-mini,
OBOWIĄZKOWY w każdym profilu)** + hash curl == manifest + to, że działa na tym urządzeniu, i dopiero wtedy instaluje go do `$VDLU_DIR/tools/<abi>/curl` (0755).
curl działa jako root → sig+hash przed exec zamyka RCE. Trwa w Tier-2: nigdy nie pobierany ponownie (poza uninstall).

**fetch-bootstrap** (WEBUI, `ensureToolchain()`): działa przed check/run/resume. `file://` = no-op, curl JUŻ
dostępny (Tier-2, LUB `module/bin/<abi>/curl` z **samo-dołączonego** modułu, LUB system) = no-op
(VDLU wykorzystuje istniejący curl), tylko `https` **bez żadnego curl** pobiera curl + tools-manifest przez webview, zapisuje
je do `.work` (base64 w kawałkach przez `ksu.exec`), wywołuje `install-tool`. Zaufanie = sprawdzenie na urządzeniu, nie pobieranie.

> 🪤 **Slim (fetch-bootstrap) ≠ obowiązkowy.** Moduł, którego `bin/` istnieje dla JEGO WŁASNYCH funkcji (np.
> niesie restic/rclone/age/tar/curl...) **nie** chudnie do ~2MB ani nie pobiera curl. VDLU przyjmuje oszczędny
> engine (gz, mini, baseline, poprawki) i **wykorzystuje** wbudowany toolchain. Tylko moduły bez własnego
> toolchainu zyskują ~2MB.

**baseline.json** (poprawka from:0): release kopiuje NIEPODPISANY `manifest.json` dostarczanej wersji do
`vdlu/baseline.json` (przychodzi wewnątrz flashowanego `.zip`, więc nie potrzebuje klucza), przy świeżej instalacji engine zasiewa `current.json` z niego (`init_paths`, tylko jeśli brak) → urządzenie
rodzi się "aktualne", bez auto-aktualizacji siebie i bez ponownego fetcha.

<!-- doc-footer -->

---

> _Ta dokumentacja została wygenerowana za pomocą Claude (Anthropic) i jest utrzymywana przez VD171. Poprawki i ulepszenia są mile widziane, zobacz [CONTRIBUTING.md](CONTRIBUTING.md)._
