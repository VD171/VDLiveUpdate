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

> **Languages:** [English](../ENGINE.md) · [العربية](../ar/ENGINE.md) · [Čeština](../cs/ENGINE.md) · Deutsch · [Español](../es/ENGINE.md) · [فارسی](../fa/ENGINE.md) · [Français](../fr/ENGINE.md) · [हिन्दी](../hi/ENGINE.md) · [Bahasa Indonesia](../id/ENGINE.md) · [Italiano](../it/ENGINE.md) · [日本語](../ja/ENGINE.md) · [한국어](../ko/ENGINE.md) · [Nederlands](../nl/ENGINE.md) · [Polski](../pl/ENGINE.md) · [Português](../pt/ENGINE.md) · [Русский](../ru/ENGINE.md) · [Svenska](../sv/ENGINE.md) · [ไทย](../th/ENGINE.md) · [Türkçe](../tr/ENGINE.md) · [Українська](../uk/ENGINE.md) · [Tiếng Việt](../vi/ENGINE.md) · [中文](../zh/ENGINE.md)

---

# VDLU-Engine (`update.sh`)

Flashloser, inkrementeller Update-Client für KSU/Magisk-Module. Implementiert den
`DIFF -> FETCH -> APPLY -> COMMIT`-Zyklus als wiederaufnehmbare Transaktion. Richtet sich nach `INTERFACES.md` (dem Gesetz
der Konvergenz).

Reines POSIX sh (mksh/busybox/toybox). **SCHLANK:** hängt nur von toybox ab (`sha256sum`/`gzip`/`base64`/`date`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c`) +
dem eingebetteten `ed25519-mini` (ed25519 verify, **kein openssl auf dem Gerät**) + einem statischen `curl`, das beim
ersten https-Update **geholt** wird (die WebUI macht das `fetch()`, persistiert es in Tier-2, und `install-tool` verifiziert seine
Signatur+Hash VOR der Verwendung). `file://` braucht kein curl. Null Abhängigkeit von `jq`.

## Aufruf

```sh
VDLU_DIR=/data/adb/<mod>/vdlu MODULE_DIR=/data/adb/modules/<mod> MODID=<mod> \
  sh $MODULE_DIR/vdlu/update.sh <cmd>
```

`rc 0` = ok, `rc != 0` = Fehler (Grund auf stderr). `vdlu-verify` wird von einer anderen Komponente geliefert
(Signatur in `INTERFACES.md §6`), die Engine ruft es nur auf.

| cmd | tut |
|---|---|
| `check` | read-only DIFF, gibt `{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}` aus, ändert nichts |
| `run` | voller LIVE-Zyklus + staget REBOOT-hard, beachtet `cancel`, Fortschritt in `journal.json` |
| `resume` | nimmt die anstehende Transaktion (`target.json`) ab der aktuellen Phase wieder auf, idempotent, swapt die `.so` **nicht** |
| `boot` | Pre-Zygote-Modus: resume **+** swapt die `staged/*.vdlu-new` -> schließt `PENDING_REBOOT`->`DONE`. Ohne anstehende Transaktion führt es einen frischen Zyklus aus und wendet alles (einschließlich der `.so`) in einem einzigen Boot an |
| `status` | gibt `journal.json` aus (oder `{"state":"idle"}`) |
| `cancel` | erzeugt `$VDLU_DIR/cancel`, ein laufendes `run` stoppt am nächsten sicheren Punkt |

## Zustandsautomat (journal.json)

```
DIFFING -> PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

`DONE` erst, sobald ein erneutes Hashen von ALLEM übereinstimmt. Falls irgendein REBOOT-hard gestaget wurde => `PENDING_REBOOT` (niemals ein
fälschliches `DONE`). `ERROR` bei jedem Fehler, ohne das Modul zu beschädigen (die angewandten LIVE-Dateien werden
aus `rollback/<v>/` zurückgesetzt, nichts "halb angewandt, das darüber lügt"). Der gutartige Austritt der `fetch`-Phase ist **`DEFERRED`**:
der Download wurde von `net_policy` verschoben (Netzwerk nicht erlaubt), plan/target bleiben erhalten und es nimmt beim nächsten
Check/Boot wieder auf (die WebUI zeigt einen blauen Info-Toast "waiting for X network", keinen Fehler). Auch ein `.zip` des Moduls, das auf den
Neustart wartet, oder ein beschäftigtes Modul endet in `DEFERRED`.

## Strenge-Garantien

- **FETCH:** gated durch `net_policy` (any/wifi/mobile, nur http/https, `file://` nie). Ein nicht-erlaubtes Netzwerk =>
  `DEFERRED` (wiederaufnehmbar), ohne Daten auszugeben. Lädt nur, was fehlt, in `<sha>.part` (curl mit
  `--connect-timeout` + `--speed-time`, hängt nie), dekomprimiert `gz` (toybox `gunzip`), prüft `sha256sum` ==
  Manifest, atomares `mv` nach `blobs/<sha>`. Ein gecachter+ok Blob wird übersprungen. Es kann den Blob aus einer unveränderten
  lokalen Datei seeden (dedup/offline). **3 Fehlschläge beim selben Blob = die Phase bricht ab, ohne etwas anzuwenden.** Es
  wird erst `FETCHED`, wenn ALLE Blobs des Plans vorhanden+verifiziert sind. Bei der
  Toolchain-Einrichtung loggt sie das aufgelöste TLS-Trust (CA-Pfad + Lesbarkeit, Bundle-Größe
  und Zertifikatszahl), sodass ein curl-`rc 77` zur Boot-Zeit in `boot.log` selbsterklärend ist
  und einen leeren Store von einem unlesbaren unterscheidet (der Boot-SELinux-Kontext-Fall).
- **APPLY** (nur aus `FETCHED`): `live`/`soft` -> Backup nach `rollback/<v>/` -> `.vdlu-tmp` -> `chmod` -> verify ->
  atomares `rename`. `reboot` -> materialisiert in `staged/<path>.vdlu-new` (berührt den Live-Inode NICHT).
  `delete[]` -> Backup -> entfernen (Dateien und Links, nie ein Verzeichnis). Idempotent (eine Datei, die bereits beim Ziel-Hash
  ist, wird übersprungen, nur ihr Modus wird gesetzt, wenn die Version ihn geändert hat). Ein Fehler setzt das bereits
  Angewandte zurück, jede Datei per Kopie und rename.
- **COMMIT:** erneutes Hashen jedes `live`/`soft`, erst dann schreibt es `current.json`. Mit gestageten Dateien =>
  `PENDING_REBOOT`. `boot` macht `mv -f staged/....vdlu-new $MODULE_DIR/<path>` (pre-zygote) + re-verifiziert +
  `DONE`.
- **cancel:** zwischen Dateien geprüft (sicherer Punkt), entfernt die im Flug befindliche `.vdlu-tmp`/`.part`, löscht `cancel`,
  lässt das Journal wiederaufnehmbar (`cancelled:true`, `error:null`).
- **mkdir-lock `$VDLU_DIR/lock.d`** serialisiert (flock ist auf toybox nicht praktikabel, stale-recovery per PID). Der
  GEDULDIGE Boot-Retry hält das Lock nicht während des Wartens (`acquire_lock_try`+release zwischen den Versuchen) noch einen
  Wakelock, was batterieschonend ist. Ein Crash/Netzwerk/Reboot mittendrin -> `resume`/`boot` macht weiter.
- `boot` wird von post-fs-data gestartet, pre-zygote. Sind Dateien gestaget, wartet der Hook darauf, bis zu 6 s, damit der `.so`-Swap erfolgt, bevor irgendein Prozess die Datei mappt. Ist nichts gestaget, läuft es im Hintergrund. Der geduldige Boot-Retry greift nur bei einer Quelle, die keine Datei ist (http), UND `boot_retry_minutes>0`, und läuft im Hintergrund.
- **profile=hardened** => `vdlu-verify` obligatorisch auf dem Manifest VOR der Verwendung, Fehler = Abbruch, Downgrade blockiert
  (monotone Version). **trusted** => verify ist best-effort, aber der Hash jedes Blobs wird IMMER geprüft.
  Downgrade ist auch hier blockiert: Für den Weg zurück das ältere `.zip` installieren.
- **Allowlist für Module-Update-Schlüssel (beide profiles):** `verify_manifest` lehnt, fail-closed, jedes Manifest ab, dessen `key_id` nicht in der konfigurierten `key_id`-Allowlist steht (siehe INTERFACES §5/§6), BEVOR die Pubkey ausgewählt wird, sodass ein Schlüssel geringeren Vertrauens, der bloß im Keyring liegt (z. B. ein Fingerprint-Feed-Schlüssel), niemals ein flashless Root-Update signieren kann. Standardsicher, wenn nicht gesetzt: Keyring mit einem Schlüssel = nur dieser eine Schlüssel, Keyring mit mehreren Schlüsseln = abgelehnt, bis `key_id` gepinnt ist.
- **Trust-Anchor-Ausschluss (VDLU#2):** die Engine IGNORIERT jeden `vdlu/`-Pfad in einem geholten Plan (`update.sh`, `vdlu-verify`, `verify/*`, `keyring/*`, config). Sie werden niemals geholt, angewandt oder gelöscht, selbst wenn ein signierter Feed sie trägt. Ein Feed kann den geräteseitigen Verifier oder Signierschlüssel niemals tauschen, der Trust-Anchor ändert sich nur durch ein vollständiges signiertes Re-Flash, sodass ein einzelner geleakter Signierschlüssel Root nicht über die Leitung persistieren kann.
- **Busy-Defer (opt-in `apply_busy_file`):** mit gesetztem `apply_busy_file` (ein absoluter Pfad, den das Host-Modul während seiner eigenen Operationen berührt, z. B. ein laufendes Backup) wird APPLY verschoben, solange dieser Pfad existiert, und ein Update tauscht niemals Moduldateien mitten in einer Operation. Die Blobs sind bereits geholt, sodass der nächste Trigger ohne erneuten Download anwendet.
- **Ein `.zip`, das auf den Neustart wartet:** Der Manager legt ein installiertes `.zip` in `modules_update/<id>` ab und setzt es beim nächsten Boot an die Stelle des Moduls, ohne Versionen zu vergleichen. `run` sieht zuerst dort nach. Identisch mit dem Live-Modul (der Installer hat es sofort aktiviert) => es wird entfernt, sonst würde es das Update rückgängig machen. Unterschiedlich => `DEFERRED`, und das Update geht nach dem Neustart weiter.
- **Zurück zu einem älteren `.zip`:** Eine Datei, die fehlt, seit `current.json` unverändert ist und nicht in `vdlu/baseline.json` steht, kam über den Feed und ging beim Flash verloren, also wird sie erneut geholt. Eine Datei, die die Baseline aufführt, wurde vom Installer entfernt und bleibt draußen.
- **Schlanke Installationen (Lite):** `vdlu/omit` führt auf, was dieses `.zip` weglässt, siehe INTERFACES §3.
- **Größen-Obergrenzen:** 128 MiB pro Datei (`MAX_FILE_BYTES`) und 2 MiB pro Manifest (`MAX_MANIFEST_BYTES`), durchgesetzt vor dem Lesen sowohl in `update.sh` als auch in `vdlu-verify` (Anti-Dekompressionsbombe / Anti-OOM).
- Degradiert anständig: fehlendes Binary / Netzwerk down / Platte voll -> ein klarer Fehler auf stderr + `state:ERROR` im
  Journal, ohne das Modul zu beschädigen.

## JSON-Parsing ohne jq

Ein gron-artiger Flattener in `awk` (reines POSIX: `substr`/`index`/`gsub`/`split`/`printf` + als Parameter übergebene
Locals) tokenisiert das Manifest Zeichen für Zeichen und emittiert eine `path<TAB>value`-Zeile pro skalarem Blatt
(`files/0/sha256<TAB>ab..`, `version<TAB>6`, `delete/0<TAB>etc/x`). Robust gegen kompaktes ODER pretty-printed
JSON. Das `sh` konsumiert es mit `grep`/`cut`, der Plan pro Datei wird in einem 2. `awk` zu TSV zusammengesetzt
(`class st mode enc sha size path`), das zu `$VDLU_DIR/plan.tsv` wird.

## State-Dateien (in `$VDLU_DIR`, Tier-2)

| Datei | Rolle |
|---|---|
| `config` | key=value (`source`/`profile`/`channel`/`net_policy`/`key_id`/`apply_busy_file`/`boot_retry_*`/…, siehe INTERFACES §5) |
| `current.json` | Manifest der AKTIVEN Version (diff base), abwesend = nie aktualisiert |
| `target.json` | gepinntes Manifest der im Flug befindlichen Transaktion (Präsenz = aktive Transaktion), wird bei `DONE` zu `current.json` |
| `plan.tsv` / `plan.del` | Plan + Fortschritt pro Datei (st) / zu löschende Pfade |
| `journal.json` | Fortschritt für die WebUI (bei jedem Übergang neu erzeugt) |
| `blobs/<sha256>` | Cache verifizierten Originalinhalts, wird geleert, wenn die Transaktion `DONE` ist |
| `rollback/<version>/<path>` | Backup überschriebener Dateien (undo, behält die letzten 3) |
| `staged/<path>.vdlu-new` | REBOOT-hard, das auf den Swap beim Boot wartet |
| `lock.d/` | mkdir-lock (flock auf toybox nicht praktikabel, stale-recovery per PID) |
| `prop.kept` | für welche veröffentlichte `module.prop` die installierte steht, wenn `vdlu/omit` deren `updateJson` beibehält |
| `tools/<abi>/curl` | geholtes statisches curl (schlankes Bootstrap), persistiert über Updates hinweg |
| `cancel` | Cancel-Anfrage |

<!-- doc-footer -->

---

> _Diese Dokumentation wurde mit Claude (Anthropic) erstellt und wird von VD171 gepflegt. Korrekturen und Verbesserungen sind willkommen, siehe [CONTRIBUTING.md](CONTRIBUTING.md)._
