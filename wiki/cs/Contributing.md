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

# Contributing

Příspěvky jsou vítány. VDLU je bezflashový, inkrementální engine pro samoaktualizaci,
vendorovaný do modulu KernelSU / APatch / Magisk. Tato stránka je praktický vývojářský
workflow. Pro to, jak kusy do sebe zapadají, přečtěte si nejprve [[Architecture]], [[Engine]] a
[[Producer]].

## Nic se nekompiluje

VDLU jsou skripty (POSIX sh, trocha Pythonu na straně release, vanilla JS pro
WebUI), takže není žádný build krok. Změnu ověříte spuštěním pipeline
end-to-end a statickou kontrolou každého kusu.

## Nejprve kontrakt svaru

Interface kontrakt mezi komponentami (CLI signatury, názvy souborů a
JSON klíče sdílené enginem, producerem a WebUI) je **zákon
konvergence**. Považujte ho za neměnný. Pokud se vaše změna dotýká
svaru producer-engine (schéma manifestu, schéma žurnálu, konfigurační klíče,
pravidlo podpisu/kanonizace), **nejprve zarovnejte interface kontrakt**, pak
změňte kód na obou stranách, aby odpovídal. Změna na jedné straně svaru bez
druhé tiše rozbije přejímatele. Viz [[Producer]] pro pravidlo kanonizace,
na kterém se podepisovač a ověřovač musí shodnout bajt po bajtu.

## Testování end-to-end před PR

Spusťte producer a engine společně na jednorázovém stromu, stejně jako to dělá
release přejímatele:

```sh
# 1. a signing key
producer/vdlu-keygen demo /tmp/k

# 2. pack a module tree into a feed
producer/vdlu-pack /tmp/tree /tmp/feed demo 1 --version-name v1

# 3. sign the manifest in place
producer/vdlu-sign /tmp/feed/manifest.json /tmp/k/demo.pem demo

# 4. verify the manifest the way the device will (RAW 32B keyring)
engine/vdlu-verify /tmp/feed/manifest.json /tmp/keyring

# 5. drive the engine against the feed (source=file:///tmp/feed in the config)
VDLU_DIR=... MODULE_DIR=... MODID=demo sh engine/update.sh check   # then run / boot
```

Pak staticky zkontrolujte každou komponentu:

```sh
sh -n engine/*.sh            # POSIX sh syntax, must pass
node --check webui/vdlu.js   # WebUI JS syntax
```

A otevřete `webui/demo.html` v prohlížeči: napodobuje most root manageru
(`ksu.exec`), takže můžete vyzkoušet panel Updates, toast postupu, zrušení
a banner restartu bez zařízení. Viz [[WebUI]].

## Domácí pravidla

- **POSIX sh na zařízení.** Žádné bashismy nad rámec `local` a žádné `jq`. Musí to
  běžet na toybox / busybox.
- **Bezpečnost je neměnná.** Každé pole manifestu je nepřátelský vstup.
  `validate_plan()` zůstává fail-closed a privátní podpisový klíč se nikdy nedotkne
  CI ani zařízení. Neuvolňujte kontrolu, aby prošel test.
- **Přísnost při selhání.** Udržujte transakci obnovitelnou: nic nehlásí "done"
  bez odpovídajícího opětovného zahashování, nic se nepřepisuje bez zálohy a
  aplikace zůstávají atomické.
- **Vždy release kvalita.** Udržujte komentáře stručné, bez zbytečných komentářů.
- **Jedna logická změna na PR.** Řekněte, co se změnilo a proč.

## Podávání issues

Otevřete issue popisující, co jste udělali, co jste očekávali a co se stalo.
Pro bug uveďte id modulu, zdrojový profil (`hardened` nebo `trusted`),
příkaz `update.sh`, který jste spustili, a relevantní `journal.json` (zaznamenává
fázi, stav a chybu). Pro funkci řekněte, které komponenty se dotýká (engine,
producer nebo WebUI), aby byl dopad na svar jasný předem.
