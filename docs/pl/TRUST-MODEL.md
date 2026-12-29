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

> **Languages:** [English](../TRUST-MODEL.md) · [العربية](../ar/TRUST-MODEL.md) · [Čeština](../cs/TRUST-MODEL.md) · [Deutsch](../de/TRUST-MODEL.md) · [Español](../es/TRUST-MODEL.md) · [فارسی](../fa/TRUST-MODEL.md) · [Français](../fr/TRUST-MODEL.md) · [हिन्दी](../hi/TRUST-MODEL.md) · [Bahasa Indonesia](../id/TRUST-MODEL.md) · [Italiano](../it/TRUST-MODEL.md) · [日本語](../ja/TRUST-MODEL.md) · [한국어](../ko/TRUST-MODEL.md) · [Nederlands](../nl/TRUST-MODEL.md) · Polski · [Português](../pt/TRUST-MODEL.md) · [Русский](../ru/TRUST-MODEL.md) · [Svenska](../sv/TRUST-MODEL.md) · [ไทย](../th/TRUST-MODEL.md) · [Türkçe](../tr/TRUST-MODEL.md) · [Українська](../uk/TRUST-MODEL.md) · [Tiếng Việt](../vi/TRUST-MODEL.md) · [中文](../zh/TRUST-MODEL.md)

---

# Polityka bezpieczeństwa i model zaufania

VDLiveUpdate (VDLU) stosuje **flashless aktualizacje root** do żywego modułu: zapisuje do
`/data/adb/modules/<mod>` i robi swap `.so` Zygisk przy rozruchu. Każde pole pobranego
manifestu (`path`, `sha256`, `delete[]`, `mode`, ...) jest **wrogim wejściem**. Zatruty feed
lub MITM je dostarcza. Ta strona to model zaufania i polityka odpowiedzialnego ujawniania.
Pełny kontrakt styku zobacz w [`INTERFACES.md`](INTERFACES.md), a wnętrze engine/producera w
[`ENGINE.md`](ENGINE.md) i [`PRODUCER.md`](PRODUCER.md), strona wiki
**Security-and-Trust-Model** niesie ten sam model dla czytelników spoza repo.

## Wspierane wersje

Poprawki bezpieczeństwa lądują w najnowszym `ENGINE_VERSION`, podpisany manifest deklaruje
minimalny engine, którego potrzebuje, przez `engine_min`, a engine na urządzeniu odmawia
manifestowi, który prosi o więcej, niż implementuje. Oczekuje się, że starsze wendorowane
engine zostaną **ponownie wendorowane**, aby pobrać poprawkę, a nie załatane w miejscu.

| ENGINE_VERSION | status |
|---|---|
| 16 (bieżący) | wspierany: urządzenie bez `curl` pobiera przez `wget` z busyboksa, a przy braku sieci o tym informuje |
| 15 | zastąpiony: gdy brakuje miejsca na kopie zapasowe, nic nie jest podmieniane, wycofanie usuwa tylko to, co utworzyła sama aktualizacja, a `.zip`, który jest jeszcze rozpakowywany, pozostaje nietknięty |
| 14 | zastąpiony: plik dodany przez nowszą wersję jest instalowany ponownie po powrocie do starszego `.zip`, `.zip` czekający na ponowne uruchomienie jest respektowany, a ten już aktywny nie może cofnąć aktualizacji, pełny dysk ani zanik zasilania nie powodują utraty oczekującej aktualizacji ani nie zostawiają uciętego pliku, `delete[]` nigdy nie usuwa katalogu, a instalacja lite pozostaje lite (`vdlu/omit`) |
| 13 | zastąpiony: każdy `run`/`resume` kończy się stanem końcowym dziennika (`ERROR` z powodem, `DONE` lub `DEFERRED`), żądanie anulowania wygasa wraz ze swoją transakcją, a ochrona przed tą samą wersją i downgrade'em działa nawet bez `current.json` |
| 12 | zastąpiony: `run` lub `boot`, który nie ma nic do zastosowania, nie zostawia już dziennika w stanie `DIFFING`, a blokada właśnie przejmowana przez inny proces nigdy nie jest brana za nieaktualną |
| 11 | zastąpiony: feed, którego `version` równa się zainstalowanemu `versionCode`, nigdy nie jest ponownie stosowany na żywym drzewie (`validate_meta` zwraca aktualny, dla obu profiles trusted i hardened), więc feed tej samej wersji nie może ponownie zahashować i nadpisać zmiany na urządzeniu, release'y są niezmienne i zawsze podbijają versionCode, więc feed tej samej wersji nigdy nie jest prawowitą aktualizacją w przód |
| 10 | zastąpiony: `clear_stale_journal` działa teraz także na początku run/resume (nie tylko przy boot), więc moduł przeflashowany na wyższy `versionCode` nie wznawia nieaktualnego planu downgrade przed restartem (zamyka okno cofania przed feedem przed restartem) |
| 9 | zastąpiony: polecenie `check` zawsze zwraca parsowalny JSON (`busy`/`offline`/`check_failed`, nigdy pustej odpowiedzi) i ogranicza czas pobrania manifestu, więc WebUI pozostaje responsywne podczas równoległego check |
| 8 | zastąpiony: redukcja planu świadoma ABI (odrzuca ścieżki innych ABI, aby przycięta pod jedno ABI instalacja przestała ponownie pobierać drzewo universal-full, czysta redukcja po `validate_plan`, fail-safe gdy ABI urządzenia jest niewykrywalne) |
| 7 | zastąpiony: nigdy nie cofać modułu wyprzedzającego feed (zainstalowany na żywo `versionCode` stanowi dolną granicę wersji "from"), self-heal przy boot nieaktualnego planu downgrade |
| 6 | zastąpiony: self-heal przy boot dla nieaktualnego journala z `target <= 0` (baseline 0 po usuniętym stubie nie napędza już żadnego UI ani akcji boot) |
| 5 | zastąpiony: wykluczenie kotwicy zaufania po stronie engine (katalog `vdlu/` jest ignorowany, nawet jeśli feed go niesie), limity 128 MiB na plik / 2 MiB na manifest |
| 4 | zastąpiony: allowlista `key_id`, odrzucanie path z dot-segmentem/końcowym-slashem, limity rozmiaru, lock w czasie check |
| <= 3 | niewspierany: ponownie wendoruj bieżący engine |

Każda zmiana weryfikacji engine lub logiki apply podbija `ENGINE_VERSION`.

## Zgłaszanie podatności

Zgłaszaj prywatnie. **Nie** otwieraj publicznej issue, PR ani wpisu na forum dla błędu
bezpieczeństwa. Użyj kontaktów projektu (zobacz [`CONTRIBUTING.md`](../CONTRIBUTING.md)):

- Telegram: **@VD_Priv8** (https://t.me/VD_Priv8)
- Kanał: **@Priv8_VD** (https://t.me/Priv8_VD)
- E-mail: **vd.priv8@pm.me**

Dołącz proszę wersję engine, używany `profile` oraz manifest lub feed, który reprodukuje
problem. Poprawki są dostarczane jako nowy `ENGINE_VERSION` z wpisem w `CHANGELOG.md`;
skoordynuj czas ujawnienia w wątku zgłoszenia.

## Model zaufania

- **Odłączone podpisy ed25519.** Producer podpisuje kanoniczny manifest na PC (openssl);
  urządzenie weryfikuje wbudowanym `ed25519-mini`, **bez openssl na urządzeniu**. Podpisana
  wiadomość to hex sha256 manifestu bez jego pola `sig` (klucze posortowane, kompaktowy,
  UTF-8), więc sign i verify wyprowadzają te same bajty na dwóch runtime'ach bez biblioteki
  JSON na urządzeniu.
- **Keyring = pubkeye RAW 32-bajtowe**, wyłącznie-flash. Keyring urządzenia dostarcza
  `<key_id>.pub` jako surowy 32-bajtowy klucz (nigdy PEM), `vdlu-pack` **wyklucza** keyring i
  binaria `verify/` z feedu, więc manifest nigdy nie może nadpisać kotwicy zaufania na
  urządzeniu po kablu.
- **Wykluczenie kotwicy zaufania po stronie engine (VDLU#2).** Niezależnie od wykluczenia po
  stronie producera powyżej, engine na urządzeniu **ignoruje** każdą ścieżkę `vdlu/`
  (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`, config) w pobranym planie. Nigdy ich
  nie pobiera, nie stosuje ani nie usuwa, nawet jeśli feed je niesie. Opublikowany feed niesie
  całe drzewo modułu, włącznie z `vdlu/`, więc engine po cichu odrzuca te ścieżki, zamiast
  odrzucać manifest: moduł nadal się aktualizuje, a kotwica zaufania zmienia się tylko przez
  pełny podpisany re-flash. Pojedynczy wyciekły klucz podpisujący nie może już podmienić
  weryfikatora ani klucza podpisującego po kablu i utrwalić roota.
- **Allowlista `key_id` module-update (fail-closed, przed wyborem pubkey).** Keyring może
  zasadnie nieść więcej niż jeden klucz (na przykład klucz fingerprint-feedu niższego zaufania
  obok klucza release). Zanim `<key_id>.pub` zostanie w ogóle wybrany, `verify_manifest`
  odrzuca każdy manifest, którego `key_id` nie ma na skonfigurowanej allowliście, w **obu**
  profiles, i odzwierciedla rozwiązany zbiór do `vdlu-verify` przez `VDLU_KEYID_ALLOW`. To
  zamyka obejście, w którym wyciekły klucz niższego zaufania mógłby inaczej podpisać pełną
  flashless aktualizację root. Domyślnie bezpieczne, gdy `key_id` nieustawione: keyring z
  **jednym kluczem** auto-przypina się do tego jednego klucza, keyring **wielokluczowy** jest
  odrzucany, dopóki `key_id` nie zostanie przypięte (rozdzielone przecinkami dla rotacji).
- **Korzeń zaufania fingerprint-feedu to osobny, przypięty path** z własnym kluczem, nigdy nie
  jest osiągalny przez powyższy path module-update.
- **Baseline to lokalne zaufane ziarno.** `baseline.json` przybywa wewnątrz flashowanego zipa (granicy zaufania instalacji), więc jest niepodpisany i bez klucza i **nie** przechodzi przez
  `vdlu-verify`, weryfikowany jest tylko manifest **pobrany** z feedu. To trzyma klucz
  podpisujący poza CI.

## Gwarancje fail-closed

- **`validate_plan` uruchamia się przed każdym fetchem lub apply.** W `do_diff`, fail-closed,
  odrzuca **cały** manifest, jeśli jakikolwiek `path` jest absolutny, zawiera segment `..` lub
  `.`, kończy się na `/`, lub zawiera znak kontrolny, jeśli jakikolwiek `sha256` nie jest
  `^[0-9a-f]{64}$`, lub jeśli jakikolwiek `mode`/`class`/`enc` jest nieprawidłowy. Żadne wrogie
  pole nie dociera do shella, a `cmd_check` nie niesie interpolacji `system()`.
- **Zawieranie path.** Każdy zapis i usunięcie jest ograniczone do `MODULE_DIR` przez
  `contained()`: apply, delete oraz `stage_file` rozruchu przechodzą przez tę samą straż.
  Symlinki w drzewie są pomijane przez producera (nigdy nie wyciekają treści spoza niego).
- **Dwa profiles, fail-closed przez inwersję.** `trusted` (prywatny, źródło staged przez SSH)
  to **jedyny** opt-in do verify best-effort, **każda** inna wartość (w tym literówka, końcowa
  spacja/CR, lub inna wielkość liter) jest traktowana jako `hardened`, gdzie poprawny podpis
  jest **obowiązkowy**, a awaria przerywa. `sha256` każdego bloba jest sprawdzany w obu
  profiles.
- **Podpis + hash przed każdym exec narzędzia.** Pobrany statyczny `curl` działa jako root,
  więc `install-tool` weryfikuje podpis tools-manifestu (ed25519-mini, obowiązkowy w **każdym**
  profile) oraz hash curla **zanim** zostanie zainstalowany i wykonany. Sig+hash przed exec
  zamyka RCE.
- **Wznawialna, pin-safe transakcja.** Manifest w locie jest przypięty w `target.json`, crash,
  utrata sieci, lub reboot wznawia z journala bez ponownego decydowania planu. Downgrade jest
  zablokowany (monotoniczny `version`), podpisane pole `module` musi równać się `MODID`, a
  `delete[]` uruchamia się tylko przy `finalize_done` (`PENDING_REBOOT` niczego nie usuwa). Nic
  nigdy nie jest "zrobione" bez pełnego re-hasha, nic nie jest nadpisywane bez wcześniejszej
  kopii zapasowej `rollback/<v>/`.

## Hardening (obrona w głąb)

- **Limity rozmiaru.** Manifest, tools-manifest oraz ścieżka pobierania `wget`/`head -c` bez
  curla są ograniczone przed odczytem (anty-OOM / anty-flood). Blob zawodzi swoją fazę po 3
  próbach. Pułapy to **128 MiB na plik** (`MAX_FILE_BYTES`) i **2 MiB na manifest**
  (`MAX_MANIFEST_BYTES`), egzekwowane w `update.sh` i odzwierciedlone w `vdlu-verify`.
- **Lock w czasie check.** `check` bierze mkdir-lock przed przebudową swojego work dir, więc
  współbieżne uruchomienie nie może się z nim ścigać.
- **Zawieranie stagingu.** `stage_file` ma tę samą straż `contained()` co prymitywy apply
  live, więc staged ścieżka reboot-hard również nie może uciec z `MODULE_DIR`.
- **TLS to obrona w głąb, nie korzeń zaufania.** Statyczny curl używa mbedTLS z magazynem
  zaufania Androida (`--capath`, override `ca_path`), gwarancją integralności jest podpis
  ed25519, sprawdzenie certyfikatu to druga warstwa.

## Zobacz też

- [`INTERFACES.md`](INTERFACES.md): niezmienny kontrakt styku (§5 config, §6 podpis, §11 toolchain).
- [`ENGINE.md`](ENGINE.md): engine po stronie urządzenia i jego maszyna stanów.
- [`PRODUCER.md`](PRODUCER.md): packing, podpisywanie, kanonikalizacja i rotacja klucza.
- Wiki: **Security-and-Trust-Model**.

<!-- doc-footer -->

---

> _Ta dokumentacja została wygenerowana za pomocą Claude (Anthropic) i jest utrzymywana przez VD171. Poprawki i ulepszenia są mile widziane, zobacz [CONTRIBUTING.md](CONTRIBUTING.md)._
