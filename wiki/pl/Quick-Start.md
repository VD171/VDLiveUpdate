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

# Quick Start

To jest lista kontrolna wdrożenia: jak wbudować (vendor) **VDLiveUpdate (VDLU)** do
modułu KernelSU / APatch / Magisk. VDLU nie jest sam modułem. Jest umieszczany w
`<module>/vdlu/` i dostarczany wewnątrz zipa Twojego modułu, aby zainstalowany moduł mógł
aktualizować się bezflashowo z podpisanego kanału, który publikujesz.

W całym tekście zastąp `<id>` swoim id klucza podpisującego, `<abi>` ABI urządzenia,
które dostarczasz (`arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`), a `<module>`
swoim drzewem modułu.

Aby poznać uzasadnienie każdego elementu, zobacz [[Engine]], [[Producer]], [[WebUI]] i
[[Security and Trust Model]].

## Układ `vdlu/` w module

To jest dokładne drzewo, które Twój moduł niesie po wdrożeniu:

```
<module>/
|-- module.prop
|-- post-fs-data.sh            # pre-zygote trigger: sh "$MODDIR/vdlu/update.sh" boot
|-- webroot/
|   `-- index.html             # your WebUI, wiring the Updates panel (step 5)
`-- vdlu/
    |-- update.sh              # the engine (vendored byte-for-byte)
    |-- vdlu-verify            # ed25519 verify shim (device-side, no openssl)
    |-- verify/
    |   `-- <abi>/ed25519-mini # per-ABI verifier binary
    |-- keyring/
    |   `-- <id>.pub           # RAW 32-byte public key (NEVER the PEM)
    |-- config.default         # profile + source + automation defaults
    `-- baseline.json          # install seed (unsigned, keyless)
```

Mutowalny stan silnika (`config`, `current.json`, dziennik, blokada, pamięć podręczna blobów)
żyje w Tier-2 w `/data/adb/<modid>/vdlu/`, poza katalogiem modułu.
`config.default` zaszczepia ten `config` Tier-2 przy pierwszym uruchomieniu. Zobacz [[Engine]], aby poznać
pełny układ stanu.

## 1. Wbuduj silnik

Skopiuj silnik, shim weryfikacji i plik binarny weryfikatora per-ABI do
`<module>/vdlu/`:

```sh
mkdir -p <module>/vdlu/verify
cp engine/update.sh   <module>/vdlu/update.sh
cp engine/vdlu-verify <module>/vdlu/vdlu-verify
cp -r verify/<abi>    <module>/vdlu/verify/<abi>    # ed25519-mini per ABI
```

Dostarczaj tylko te ABI, które wspierasz. Twój `customize.sh` może przyciąć `verify/` do
ABI urządzenia w czasie instalacji.

## 2. Wygeneruj klucz podpisujący (jednorazowo)

```sh
producer/vdlu-keygen <id> ./keys
```

To emituje trzy pliki:

- `<id>.pem`: klucz prywatny. Trzymaj go z dala od każdego urządzenia i poza każdym pushem
  do repozytorium lub sekretem CI.
- `<id>.pub`: klucz publiczny PEM. Tylko po stronie PC (używany przez `vdlu-sign`).
- `<id>.pub.raw`: surowy 32-bajtowy klucz publiczny, dla keyringa urządzenia.

Zobacz [[Security and Trust Model]], aby dowiedzieć się, dlaczego podział ma znaczenie.

## 3. Osadź surowy klucz publiczny

Keyring urządzenia trzyma **surowy 32-bajtowy** klucz, nigdy PEM. `ed25519-mini`
nie może odczytać PEM, więc skopiowanie PEM tutaj łamie weryfikację na urządzeniu:

```sh
mkdir -p <module>/vdlu/keyring
cp ./keys/<id>.pub.raw <module>/vdlu/keyring/<id>.pub
```

Keyring jest stabilny między wydaniami: zmienia się tylko przy rotacji klucza. Przy
ponownym wbudowaniu **zweryfikuj go, nie nadpisuj**.

## 4. Napisz konfigurację

Dostarcz `config.default` w `<module>/vdlu/`. Zaszczepia on `config` Tier-2 przy pierwszym
uruchomieniu:

```
auto_on_reboot=1
auto_on_webui_open=1
source=https://<user>.github.io/<repo>/<module>
channel=stable
profile=hardened        # public feed: signature mandatory, downgrade blocked
net_policy=any
pubkey_dir=keyring
```

Użyj `profile=trusted` tylko dla prywatnego źródła `file://` lub SSH (weryfikacja jest
best-effort tam, ale `sha256` każdego bloba i tak jest sprawdzany). Każda wartość inna
niż dosłowne `trusted` jest traktowana jako `hardened`, fail-closed. Zobacz
[[Security and Trust Model]], aby poznać pełną semantykę profili.

## 5. Podepnij wyzwalacze

**Przy restarcie** (`auto_on_reboot`): wywołaj silnik przed-zygote z
`post-fs-data.sh`, aby zetapowane pliki klasy reboot (`.so`, nakładka `/system`,
`sepolicy.rule`) podmieniły się bez dodatkowego restartu:

```sh
# <module>/post-fs-data.sh
MODDIR=${0%/*}
export MODID=<module> MODULE_DIR="$MODDIR" VDLU_DIR=/data/adb/<module>/vdlu
[ -f "$VDLU_DIR/config" ] || { mkdir -p "$VDLU_DIR" && cp "$MODDIR/vdlu/config.default" "$VDLU_DIR/config"; } 2>/dev/null
# auto_on_reboot=0 means "do not look for updates at boot". Files already staged by an update the user asked for are
# always swapped in, or they would wait forever. A failed update waits for the user.
pending=0
grep '"reboot_pending":true' "$VDLU_DIR/journal.json" 2>/dev/null | grep -qv '"state":"ERROR"' && pending=1
if [ "$pending" = 1 ] || grep -q '^auto_on_reboot=1' "$VDLU_DIR/config" 2>/dev/null; then
	sh "$MODDIR/vdlu/update.sh" boot &
	engine=$!
	# Staged files must land before zygote and need no network: wait for them, but never more than 6 s, because every
	# module shares the time the manager allows here. Any other boot may wait for the network, so it is not waited for.
	n=0
	while [ "$pending" = 1 ] && kill -0 "$engine" 2>/dev/null && [ "$n" -lt 60 ]; do sleep 0.1; n=$((n + 1)); done
fi
```

**Przy otwarciu WebUI** (`auto_on_webui_open`): podepnij gotowy do wstawienia panel Updates w swoim
`webroot/index.html`:

```html
<link rel="stylesheet" href="vdlu.css">
<script src="vdlu.js"></script>
<script>
  VDLU.init({
    moduleDir: '/data/adb/modules/' + MODID,
    vdluDir:   '/data/adb/' + MODID + '/vdlu',
    modid:     MODID,
    module:    'YourModule'
  });
  VDLU.onWebUIOpen();                                            // journal + banner + auto_on_webui_open
  VDLU.mountUpdatesPanel(document.getElementById('b-updates'));  // the "Updates" tab
</script>
```

`vdlu.js` i `vdlu.css` są wbudowane z `webui/`. Tłumaczenie można dodać
za pomocą `i18n: window.VDLU_I18N_<LANG>`. Zobacz [[WebUI]], aby poznać kontrakt panelu.

## 6. Podpisz kanał w swoim przepływie wydania

Przy każdym wydaniu spakuj końcowe drzewo modułu i podpisz manifest. Trzymaj klucz prywatny
na maszynie operatora, nigdy w CI:

```sh
producer/vdlu-pack  <module>  ./out  <module> <versionCode> \
                    --version-name v<versionCode> --channel stable \
                    [--prev ./prev/manifest.json]      # delete[] = paths gone since prev
producer/vdlu-sign  ./out/manifest.json  ./keys/<id>.pem  <id>
# publish ./out/{manifest.json,blobs/} to <source>
```

`vdlu-pack` jest adresowany treścią i deduplikujący, więc publikowanie jest przyrostowe:
niezmienione bloby nigdy nie są ponownie wypychane. Zobacz [[Producer]] i [[Feed Format]].

## 7. Dostarcz baseline

Wygeneruj `baseline.json` nad dostarczonym drzewem i umieść go w
`<module>/vdlu/baseline.json`. Zaszczepia `current.json` przy świeżej instalacji, aby
urządzenie rodziło się "aktualne" i nie pobierało ponownie swojej własnej dostarczonej wersji. To
**lokalny zaufany zalążek**: niepodpisany i bezkluczowy, więc CI może zbudować go bez
dotykania klucza podpisującego:

```sh
producer/vdlu-pack  <module>  ./seed  <module> <versionCode> --version-name v<versionCode>
cp ./seed/manifest.json <module>/vdlu/baseline.json
```

Jest niefatalny, jeśli nieobecny: urządzenie po prostu zaczyna od wersji `0` przy
pierwszej aktualizacji.

## 8. Posprzątaj przy odinstalowaniu

Katalog stanu znajduje się poza modułem, więc menedżer nie usuwa go razem z modułem. Bez sprzątania kopie rollback, pamięć podręczna pobierania i journal zostają na urządzeniu, a późniejsza instalacja uznałaby ten journal za własny. Dodaj to do `uninstall.sh`:

```sh
VDLU_DIR=/data/adb/<module>/vdlu
case "${VDLU_DIR:-}" in
  /data/adb/?*/vdlu)
    if [ -d "$VDLU_DIR" ] && [ ! -L "$VDLU_DIR" ]; then
      for _v in "$VDLU_DIR"/* "$VDLU_DIR"/.[!.]* "$VDLU_DIR"/..?*; do
        [ -e "$_v" ] || [ -L "$_v" ] || continue
        [ "${_v##*/}" = config ] || rm -rf "$_v"
      done
    fi ;;
esac
```

`config` przechowuje wybory użytkownika, dlatego jako jedyny zostaje.

---

To całe wdrożenie. Zanim dostarczysz, `sh -n <module>/vdlu/update.sh`
musi przejść i powinieneś przetestować producenta i silnik od początku do końca, jak pokazano w
[[Contributing]] i [[Producer]].
