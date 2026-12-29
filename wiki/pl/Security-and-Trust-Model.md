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

VDLU aktualizuje moduł w miejscu, przez sieć, jako root. To dużo mocy wycelowanej w plik, który pochodzi z kanału, więc cały silnik jest zbudowany na jednym założeniu:

> **Każde pole w manifeście to wrogie wejście.**

Kanał może być zatruty u źródła lub podmieniony i zniekształcony w tranzycie przez MITM. Gdy tak się dzieje, manifest wciąż przybywa, wyglądając jak manifest: niesie ścieżki plików, ciągi `sha256`, listę `delete[]`, tryby, klasy i flagę kodowania. VDLU nie traktuje żadnego z nich jako godnego zaufania. Waliduje cały plan, zanim pobierze pojedynczy bajt, i nigdy nie pozwala, aby wartość manifestu dotarła do powłoki.

Ta strona to pełna historia zaufania. Zobacz [[Feed Format]], aby poznać schemat manifestu, który waliduje, oraz [[Engine]], aby zobaczyć, gdzie te kontrole siedzą w transakcji DIFF -> FETCH -> APPLY -> COMMIT.

---

## Wspierane wersje

Poprawki bezpieczeństwa lądują w najnowszym `ENGINE_VERSION`. Podpisany manifest deklaruje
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

---

## Idea przewodnia: fail-closed, zanim cokolwiek się stanie

`validate_plan()` działa wewnątrz fazy `check`/diff, **przed** każdym pobraniem i **przed** każdym zastosowaniem. Przechodzi każdy wpis w planowanym drzewie plików i każdy wpis w `delete[]`, a jeśli jakikolwiek pojedynczy wpis jest zniekształcony, **odrzuca cały manifest** i transakcja nigdy się nie zaczyna. Nie ma częściowej akceptacji, nie ma "pomiń zły i zastosuj resztę". Jedno złe pole zatruwa całą partię, celowo.

Manifest jest akceptowany tylko wtedy, gdy **wszystkie** z tych warunków zachodzą dla **każdego** wpisu:

| Pole | Reguła | Dlaczego |
|---|---|---|
| `path` | nieabsolutna, bez komponentu `..`, bez komponentu `.`, bez wiodącego `./`, bez osadzonego `/./`, bez końcowego ukośnika, bez znaku sterującego (tab / nowa linia) | ścieżka musi pozostać wewnątrz `MODULE_DIR`, ścieżka absolutna lub `..` to zapis-gdziekolwiek |
| `sha256` | pasuje dokładnie do `^[0-9a-f]{64}$` | nieszesnastkowy sha w przeciwnym razie zostałby interpolowany do ścieżki powłoki, to jest adres treści, więc musi być czystym skrótem szesnastkowym i niczym więcej |
| `mode` | tylko ósemkowy (`[0-7]`) | ciąg trybu staje się argumentem `chmod` |
| `size` | tylko cyfry i `<=` pułapowi rozmiaru silnika | ogranicza pobieranie i dekompresję |
| `class` | dokładnie `live`, `soft` lub `reboot` | klasa decyduje, czy plik stosuje się na żywo, czy jest etapowany do restartu |
| `enc` | dokładnie `raw` lub `gz` | kodowanie decyduje, czy blob jest rozpakowywany gunzipem |
| wpisy `delete[]` | te same reguły ścieżki co powyżej | wpis `delete[]` napędza usunięcie, niesprawdzone `..` byłoby `rm` poza drzewem |

Ponieważ to działa najpierw, zatruty manifest nigdy nie może zapisać poza modułem, nigdy nie może usunąć poza modułem i nigdy nie może wstrzyknąć nieszesnastkowego tokenu do wiersza poleceń.

### Wartości manifestu nigdy nie dotykają powłoki

Druga połowa reguły: nawet po tym, jak wartość przejdzie walidację, nigdy nie jest interpolowana do `sh` i nigdy nie jest podawana do `awk system()`. Polecenie check zostało celowo przepisane tak, aby nie zawierało żadnego wywołania `system()`. Adresowanie treścią robi resztę pracy: blob jest pobierany przez swój `sha256`, zapisywany do ścieżki pamięci podręcznej nazwanej tym samym `sha256`, a pobrane bajty są ponownie haszowane i porównywane, zanim cokolwiek zostanie zastosowane. Wartość, która nie jest czystym 64-znakowym skrótem szesnastkowym, nigdy nie dociera tak daleko, ponieważ `validate_plan()` już ją odrzucił.

### Druga linia obrony w czasie zastosowania

`validate_plan()` blokuje `..` **leksykalnie**, ale wcześniej istniejące dowiązanie symboliczne już wewnątrz drzewa mogło nadal przekierować zapis. Więc w czasie zastosowania `contained()` rozwiązuje rzeczywistą ścieżkę docelową i potwierdza, że siedzi ona pod bazą modułu, zawodząc zamknięta (fail-closed), gdy nie może jej rozwiązać. Zapisy są atomowe (zapis do nazwy tymczasowej, następnie `rename` nad celem), a każde nadpisanie jest najpierw kopiowane do `rollback/`. Nieudana kopia zapasowa przerywa zastosowanie, zamiast nadpisać bez siatki bezpieczeństwa.

---

## Dwa profile

VDLU działa w jednym z dwóch profili zaufania, ustawianym przez `profile=` w konfiguracji.

### `hardened` (publiczny domyślny)

- **Podpis jest obowiązkowy.** Manifest musi nieść ważny podpis ed25519 z klucza w keyringu na urządzeniu, albo transakcja przerywa.
- **Cofnięcie wersji jest zablokowane.** Manifest, którego `version` jest niższa niż zainstalowana wersja, jest odrzucany. Atakujący nie może cofnąć Cię do znanej podatnej kompilacji.
- To profil dla każdego modułu dystrybuowanego publicznie przez `https://`.

### `trusted` (prywatne, źródło etapowane przez SSH)

- Weryfikacja podpisu jest **best-effort**: źródło to prywatny `file://` lub etapowany przez SSH kanał, który kontrolujesz, więc brakujący lub nieweryfikowalny podpis nie przerywa twardo.
- **Ale `sha256` każdego bloba i tak jest zawsze sprawdzany.** `trusted` rozluźnia *kto podpisał manifest*, nigdy *czy bajty pasują do planu*. Integralność treści jest nienegocjowalna w obu profilach.

---

## Fail-closed przez inwersję

To jest subtelna część i to jest część, którą większość systemów robi źle.

`trusted` to **jedyny** ciąg, który włącza rozluźnioną weryfikację. Silnik nie testuje "czy to `hardened`?" Testuje "czy to **nie jest** `trusted`?":

```sh
prof=$(cfg profile hardened | tr -d '[:space:]')
...
if [ "$prof" != trusted ]; then
    # signature mandatory
fi
```

Więc **cokolwiek** innego niż dosłowne `trusted` rozwiązuje się do zachowania hardened:

- linii brakuje całkowicie -> hardened
- literówka jak `hardend` -> hardened
- `trusted ` z końcową spacją lub `\r` z CRLF -> hardened
- `Trusted` ze złą wielkością liter -> hardened
- wartość zniekształcona przez MITM -> hardened

Wcześniejsza wersja domyślnie ustawiała *brakującą* linię na hardened, co wciąż pozostawiało uszkodzoną *wartość* wpadającą do otwartej ścieżki. To był fail-open: zniekształcony ciąg profilu mógł po cichu zaakceptować niepodpisany manifest, a niepodpisany manifest oznacza dostarczony przez atakującego `.so` podmieniony pod MITM, co jest zdalnym wykonaniem kodu na poziomie roota. Inwersja to zamyka. Jedynym sposobem na uzyskanie rozluźnionej weryfikacji jest przeliterowanie `trusted` dokładnie, a nawet wtedy skróty blobów są sprawdzane. Silnik nigdy nie jest o jedną literówkę od zaakceptowania niepodpisanego kodu. (`tr -d` usuwa błądzące białe znaki, aby legalne `trusted` z niechlujnym odstępem nie było błędnie odrzucone, bez ponownego otwierania dziury.)

**Ten test jest nośny. Musi pozostać `!= trusted` i nigdy nie stać się `== hardened`.**

---

## Manifest jest związany z modułem

Pojedynczy klucz wydania podpisuje wiele modułów. Więc manifest, który jest ważnie podpisany, dla *innego* modułu, mógłby w zasadzie zostać podany temu (zła konfiguracja kanału, podmiana źródła lub przekierowanie MITM) i jego podpis by się sprawdził.

VDLU zamyka to wiązaniem: podpisane pole `module` wewnątrz manifestu musi równać się `MODID` tej instalacji, albo manifest jest odrzucany jako kanał międzymodułowy. Ponieważ `module` jest wewnątrz podpisanej formy kanonicznej, atakujący nie może go zmienić bez złamania podpisu. Ważnie podpisany kanał dla modułu B po prostu nie może być zastosowany do modułu A.

---

## Oszczędny weryfikator na urządzeniu

Weryfikacja na urządzeniu używa **ed25519-mini**, maleńkiego weryfikatora tylko-do-weryfikacji zbudowanego na TweetNaCl (domena publiczna). **Na urządzeniu nie ma `openssl`.**

- Wpis keyringa to **surowy 32-bajtowy klucz publiczny**, przechowywany jako `keyring/<key_id>.pub`. (Klucz publiczny PEM jest artefaktem tylko po stronie PC. Skopiowanie PEM do keyringa na urządzeniu łamie weryfikację, ponieważ weryfikator oczekuje dokładnie 32 surowych bajtów.)
- `vdlu-verify <manifest.json> <keyring_dir>` rekonstruuje formę kanoniczną (tekst manifestu z usuniętym polem `sig`, kompaktowy, posortowane klucze), haszuje ją do 64-znakowej szesnastkowej wiadomości, którą obejmuje podpis, dekoduje podpis base64, sprawdza, że ma 64 bajty, i pyta `ed25519-mini <pub32> <msg> <sig64>` o werdykt. rc 0 = ważny, cokolwiek innego = odrzucenie.
- Dla każdego ABI jest jeden plik binarny (arm64-v8a, armeabi-v7a, x86, x86_64), zlinkowany tylko z bionic, z `PROVENANCE.json` przypinającym dokładne źródła TweetNaCl, skrót wrappera i flagi budowania, więc rzecz działająca jako root jest audytowalna.
- `key_id` z manifestu jest sam sanityzowany (bez `/`, bez `..`, bez cudzysłowu), zanim zostanie użyty do wyboru pliku keyringa, więc nie może uciec z katalogu keyringa.

### Keyring jest tylko-z-flasha, weryfikuj-nie-kopiuj, stabilny

Keyring dostarczany jest wewnątrz modułu w czasie flashowania i nie jest przepisywany przez silnik aktualizacji. Przy ponownym wbudowaniu reguła brzmi **weryfikuj, nie kopiuj**: keyring zmienia się tylko przy celowej rotacji klucza, nigdy jako efekt uboczny aktualizacji.

### Rotacja klucza nie unieruchamia starszych instalacji

Gdy klucz podpisujący jest rotowany, keyring dostarcza **zarówno bieżący, jak i poprzedni surowy klucz publiczny**. Weryfikator wybiera plik klucza po `key_id` manifestu, więc kanał wciąż podpisany starym kluczem weryfikuje się względem starego pubkey, a kanał podpisany nowym kluczem weryfikuje się względem nowego. Urządzenie, które nie zaktualizowało się poza rotację, działa dalej. Nic nie jest porzucone.

---

## Lista dozwolonych key_id dla aktualizacji modułu

Rotacja klucza już oznacza, że keyring może legalnie zawierać więcej niż jeden klucz, a moduł może zawierać więcej niż jeden z drugiego powodu: może dostarczać klucz o niższym zaufaniu, który podpisuje *inny* kanał. Kanał fingerprint to dokładnie ten przypadek. Moduł może nieść wąski klucz, którego jedynym zadaniem jest podpisywanie kanału fingerprint, siedzący w tym samym keyringu tuż obok klucza wydania, który podpisuje sam moduł.

To rodzi pytanie, na które sama historia rotacji nie odpowiada: gdy w keyringu żyją dwa klucze, *który* z nich może podpisać **aktualizację modułu**? Aktualizacja modułu to najpotężniejsza rzecz, o jaką manifest może poprosić, ponieważ przepisuje pliki, które urządzenie uruchamia jako root. Weryfikator wybierał wcześniej pubkey wskazany przez `key_id` manifestu i akceptował dowolny klucz, który akurat był obecny w keyringu. Więc klucz kanału fingerprint o niższym zaufaniu, gdyby wyciekł, mógłby podpisać manifest aktualizacji modułu, a urządzenie by to uhonorowało. To jest obejście korzenia zaufania: klucz przeznaczony do jednego wąskiego zadania mógł napędzić pełną bezflashową aktualizację roota.

Poprawka przypina akceptowany `key_id` aktualizacji modułu do fail-closed **listy dozwolonych**, sprawdzanej **zanim** pubkey zostanie w ogóle wybrany. Kluczem konfiguracji jest `key_id`, a silnik rozwiązuje go tak:

- **Keyring z jednym kluczem automatycznie przypina ten jeden klucz.** Powszechny przypadek nie potrzebuje żadnej konfiguracji: jeśli keyring zawiera dokładnie jeden klucz, to ten klucz *jest* listą dozwolonych i nic innego nie może podpisać aktualizacji modułu.
- **Keyring z wieloma kluczami musi ustawić `key_id`.** W chwili, gdy pojawia się drugi klucz, silnik odmawia zgadywania. Zawodzi w trybie zamkniętym z komunikatem "multiple keys in keyring; config must pin key_id", dopóki konfiguracja nie wskaże klucza (lub kluczy, rozdzielonych przecinkami podczas okna rotacji), który może podpisywać aktualizacje modułu.

Ponieważ sprawdzenie odbywa się przed wyborem pubkey, manifest wskazujący klucz, który jest obecny, ale nie na liście dozwolonych, jest odrzucany bez ładowania tego klucza przez weryfikator. Rozwiązany zestaw jest odzwierciedlany w `vdlu-verify` przez `VDLU_KEYID_ALLOW`, więc oszczędny kontroler na urządzeniu wymusza to samo przypięcie i oba nie mogą się różnić. Obowiązuje to w **obu** profilach: zarówno `hardened`, jak i `trusted` konsultują listę dozwolonych, ponieważ lista dozwolonych decyduje, *który klucz* jest prawidłowym korzeniem aktualizacji modułu, a nie *czy* podpis jest wymagany.

Kanał fingerprint zachowuje własny, oddzielny przypięty korzeń zaufania, `FEED_KEY_ID`. To odrębny korzeń z odrębnym zadaniem, nigdy nieosiągalny przez powyższą ścieżkę aktualizacji modułu, więc przypięcie listy dozwolonych aktualizacji modułu go nie dotyka, a wyciekły klucz kanału wciąż nie może podpisać aktualizacji modułu. Ta zmiana podniosła `ENGINE_VERSION` do 4.

---

## Wykluczenie kotwicy zaufania po stronie silnika

Lista dozwolonych powyżej decyduje, *który* klucz może podpisać aktualizację modułu. Późniejsza zmiana (`ENGINE_VERSION` 5) zamyka sąsiednie ryzyko z drugiej strony: czego poprawnie podpisany feed w ogóle może dotknąć. Opublikowany feed niesie całe drzewo modułu, a to drzewo zawiera własny katalog `vdlu/` modułu: silnik, shim `vdlu-verify`, binaria `verify/`, keyring i config. To jest kotwica zaufania. Gdyby aktualizacja mogła je przepisać, pojedynczy wyciekły klucz podpisujący mógłby dostarczyć nowy weryfikator lub nowy keyring i utrwalić roota w nieskończoność.

Dlatego silnik **ignoruje** każdą ścieżkę `vdlu/` w pobranym planie. Nigdy ich nie pobiera, nie stosuje ani nie usuwa, nawet gdy manifest je wymienia, i nie odrzuca też manifestu: reszta modułu nadal aktualizuje się normalnie, a tylko ścieżki `vdlu/` są po cichu odrzucane. Kotwica zaufania może zmienić się **tylko** przez pełny podpisany re-flash zipa modułu, nigdy po kablu. To uzupełnia wykluczenie po stronie producera w `vdlu-pack` (które w pierwszej kolejności trzyma te ścieżki poza feedem) o drugą, niezależną straż na urządzeniu. Ta sama zmiana obniżyła też pułapy hardeningu do **128 MiB na plik** i **2 MiB na manifest**. Zgłoszone przez Solomag (VD-Modules#1).

---

## Co zamyka manifest narzędzi

Oszczędny bootstrap pobierania pobiera statyczny `curl` przy pierwszym użyciu dla modułów, które nie dostarczają własnego. Ponieważ ten plik binarny działa jako root, jego własny podpis manifestu (ed25519-mini) i jego skrót są **obowiązkowe w każdym profilu**, łącznie z `trusted`, zanim kiedykolwiek zostanie zainstalowany lub wykonany. Webview jest tylko transportem. Zaufanie pochodzi z podpisu i kontroli skrótu na urządzeniu, nigdy z faktu, że pobieranie się powiodło.

---

## Czego atakujący NIE MOŻE zrobić

Nawet posiadając kanał lub siedząc na łączu jako pełny MITM, atakujący nie może:

- **Zapisać poza modułem.** Ścieżki absolutne, `..`, `.`, znaki sterujące i końcowe ukośniki są odrzucane przed każdym zastosowaniem, a przekierowanie dowiązaniem symbolicznym jest wychwytywane ponownie w czasie zastosowania.
- **Usunąć poza modułem.** Wpisy `delete[]` przechodzą tę samą walidację ścieżki.
- **Wstrzyknąć polecenie.** Żadna wartość manifestu nie jest interpolowana do powłoki ani `awk system()`. `sha256` musi być czystym 64-znakowym szesnastkowym, albo cały manifest jest odrzucany.
- **Dostarczyć niepodpisany kod do publicznej instalacji.** `hardened` czyni podpis obowiązkowym, a profil jest fail-closed przez inwersję, więc żadna literówka ani zniekształcona wartość tego nie obniży.
- **Podpisać aktualizację modułu kluczem o niższym zaufaniu.** `key_id` aktualizacji modułu jest przypięty do fail-closed listy dozwolonych, sprawdzanej przed wyborem pubkey, więc wyciekły klucz kanału fingerprint współdzielący keyring nie może podpisać pełnej aktualizacji roota.
- **Podać tutaj podpisany kanał innego modułu.** Podpisane pole `module` musi równać się temu `MODID`.
- **Cofnąć Cię.** Cofnięcie wersji jest zablokowane w każdym profilu.
- **Uszkodzić blob niewykryty.** Każdy pobrany blob jest ponownie haszowany względem `sha256` manifestu w obu profilach. Niezgodność po trzech próbach przerywa fazę bez zastosowania czegokolwiek.
- **Podmienić fałszywy pobieracz roota.** Zbootstrapowany `curl` jest sprawdzany pod kątem podpisu i skrótu, zanim zostanie zainstalowany lub uruchomiony, w każdym profilu.
- **Połowicznie zastosować uszkodzoną aktualizację.** Transakcja osiąga `DONE` tylko wtedy, gdy ponowne obliczenie skrótu wszystkiego się zgadza. Nieudane zastosowanie cofa się, zamiast nadpisać bez kopii zapasowej.

---

Zobacz także: [[Feed Format]] dla schematu manifestu, [[Engine]] dla transakcji, w której te kontrole żyją, oraz [[Architecture]] dla całościowego obrazu.
