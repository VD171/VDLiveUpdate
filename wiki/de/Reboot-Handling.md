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

# Reboot Handling

Der ganze Sinn von VDLU ist, ein Modul zu aktualisieren, ohne es neu zu flashen, und, wo immer möglich, ohne überhaupt neu zu starten. Die meisten Dateien in einem Modul können ersetzt werden, während das Gerät läuft. Ein paar können es wirklich nicht, weil der Kernel oder der Zygote-Prozess sie bereits gemappt hat und eine Änderung erst beim nächsten Boot bemerkt.

VDLUs Aufgabe ist, diese zwei Gruppen automatisch auseinanderzuhalten, alles, was es sicher kann, **live** anzuwenden und nur die wirklich boot-gebundenen Dateien auf einen Neustart zu verschieben, den es klar markiert. Diese Seite erklärt, wie.

Für die Engine-Mechanik darunter siehe [[Engine]]. Für das große Bild siehe [[Architecture]].

## Warum nicht einfach jedes Mal neu starten

Ein Neustart ist das Teuerste, das ein Update von jemandem verlangen kann. Er unterbricht, was auch immer sie tun, er dauert eine Minute oder mehr, und er trainiert Menschen, Updates zu fürchten. Ein guter inkrementeller Updater sollte sich unsichtbar anfühlen: du tippst auf Update, ein paar Dateien ändern sich unter dem laufenden System, und du bist bereits auf der neuen Version.

Also kehrt VDLU die übliche Annahme um. Der Standard ist live. Eine Datei wird nur dann auf einen Neustart verschoben, wenn sie nachweislich eine der kernel- oder zygote-gebundenen Arten ist, und selbst dann wartet nur diese Datei. Alles um sie herum aktualisiert sich weiterhin sofort.

## Die drei Klassen

Jeder Datei im Feed wird eine Klasse zugewiesen. Der Producer kann sie im Manifest explizit setzen, aber in der Praxis wird die Klasse aus dem Pfad abgeleitet, und die Engine wird eine Datei nur je in Richtung `reboot` hochstufen, nie in Richtung `live` herabstufen. Die Klassen sind:

**LIVE** ist der häufige Fall: Web-UI-Assets, Binaries, Skripte, die bei Bedarf gelesen werden, Konfig-Dateien, `module.prop` und alles andere, das nicht von den Regeln unten erfasst wird. Eine Live-Datei wird gesichert und dann atomar über das Ziel umbenannt, während das System läuft. Kein Neustart, und die Änderung ist in dem Moment wirksam, in dem das Rename landet.

**SOFT** sind die eigenen Lebenszyklus-Skripte des Moduls: `service.sh`, `post-fs-data.sh` und `boot-completed.sh`. Diese werden genau wie LIVE-Dateien live angewendet, sodass die neue Kopie bereits auf der Platte ist. Der Grund, warum sie ihre eigene Klasse bekommen, ist, dass das laufende System die alte Kopie diesen Boot bereits ausgeführt hat. Die neue läuft einfach nächsten Boot, ohne Bereitstellung und ohne Banner. Es gibt nichts zu verschieben, nur eine natürliche Übergabe.

**REBOOT-hard** ist der kleine Satz, der sich unter einem laufenden System nicht ändern kann:

- native Bibliotheken, `*.so` (alles unter einem `zygisk/`-Pfad), weil zygote sie beim Start in jede App mappt;
- `/system`-Overlay-Dateien, weil das Overlay beim Boot gemountet wird;
- `sepolicy.rule`-Dateien, weil die SELinux-Policy früh geladen wird.

Eine REBOOT-hard-Datei wird nie über ihren Live-Inode geschrieben, während das System läuft. Eine `.so` zu überschreiben, die zygote bereits gemappt hat, ist, wie man Abstürze und inkonsistenten Zustand bekommt. Stattdessen wird der neue Inhalt neben das Zustandsverzeichnis **bereitgestellt** und beim nächsten Boot eingetauscht, bevor irgendetwas ihn mappen kann.

## Pfad zu Klasse, auf einen Blick

Die Engine leitet die Klasse aus dem Pfad so ab:

| Pfadmuster | Klasse | Angewendet |
|---|---|---|
| `zygisk/**`, `**/zygisk/**` (die `.so`-Dateien) | REBOOT-hard | bereitgestellt, pre-zygote beim Boot getauscht |
| `system/**` (Overlay) | REBOOT-hard | bereitgestellt, beim Boot getauscht |
| `*.rule` (sepolicy) | REBOOT-hard | bereitgestellt, beim Boot getauscht |
| `service.sh`, `post-fs-data.sh`, `boot-completed.sh` | SOFT | live geschrieben, läuft nächsten Boot |
| `webroot/**`, `bin/**`, `lib/**`, configs, `module.prop`, alles andere | LIVE | live geschrieben, sofort wirksam |

Das Manifest kann eine explizite `class` pro Datei tragen, aber die abgeleitete Klasse wirkt als Untergrenze: wenn eine Datei nach ihrem Pfad REBOOT-hard aussieht, wird sie als REBOOT-hard behandelt, selbst wenn das Manifest etwas anderes sagt. Das hält einen falsch beschrifteten Feed davon ab, je zu versuchen, eine `.so` hot-zu-tauschen.

## Wie ein Lauf beide Gruppen auf einmal handhabt

Während eines normalen `run` (der DIFF-zu-FETCH-zu-APPLY-zu-COMMIT-Zyklus, beschrieben in [[Engine]]) werden die zwei Gruppen in derselben Transaktion gehandhabt:

```
run:
  LIVE + SOFT  --> backup -> write .vdlu-tmp -> verify -> atomic rename   (effective now)
  REBOOT-hard  --> materialize into staged/<path>.vdlu-new                (live inode untouched)

  re-hash every LIVE + SOFT file
       |
       +-- nothing staged  --> DONE
       +-- something staged --> PENDING_REBOOT  (reboot banner in the WebUI)
```

Also bist du nach einem Lauf, der eine `.so` berührt hat, bereits auf der neuen Version für jede Live-Datei, und nur die bereitgestellten Teile warten. Das Journal meldet `reboot_pending`, und die WebUI zeigt ein persistentes Banner, das zu einem Neustart einlädt, um die bereitgestellten Dateien zu aktivieren. Es gibt kein falsches "done": ein Lauf mit bereitgestellten Dateien endet in `PENDING_REBOOT`, nicht `DONE`.

## Der Tausch beim Boot

Die bereitgestellten Dateien werden vom `boot`-Befehl angewendet, den das Host-Modul in `post-fs-data.sh` verdrahtet, sodass der Tausch **pre-zygote** erfolgt, bevor irgendein Prozess die neue `.so` mappen kann: Mit bereitgestellten Dateien wartet der Hook auf ihn, bis zu 6 s, und ohne läuft er im Hintergrund.

`boot` führt ein `resume` (um jede unterbrochene Phase abzuschließen) und dann den Tausch aus. Für jede bereitgestellte REBOOT-hard-Datei:

1. bestätigt es, dass der bereitgestellte Pfad innerhalb des Modulverzeichnisses bleibt (eine Containment-Prüfung);
2. hasht `staged/<path>.vdlu-new` erneut gegen den Manifest-Hash;
3. sichert die aktuelle Live-Datei;
4. `mv -f` die bereitgestellte Datei über die Live-Datei und `chmod`-t sie;
5. hasht die jetzt an ihrem Platz befindliche Datei erneut, um zu bestätigen, dass der Tausch korrekt landete;
6. markiert sie als angewendet.

Erst wenn jede bereitgestellte Datei getauscht und erneut verifiziert ist, schließt die Transaktion von `PENDING_REBOOT` zu `DONE`. Schlägt ein Schritt fehl, zeichnet das Journal den Fehler auf und das Modul behält seine vorherigen Dateien. Nichts wird halb getauscht gelassen.

Weil der Tausch eine Folge von erneutem Hashen und atomaren Umbenennungen ist, ist das Ausführen von `boot` sicher, selbst wenn es letztes Mal unterbrochen wurde. Es nimmt die bereitgestellten Dateien einfach wieder auf.

## auto_on_reboot

Die Bereitstellung ist nur die Hälfte eines neustartfreien Gefühls. Die andere Hälfte ist, dass der Nutzer sich nie merken sollte, den Tausch auszuführen. Mit `auto_on_reboot=1` in der Konfig ruft das `post-fs-data.sh` des Host-Moduls `update.sh boot` bei jedem Boot auf. Das bedeutet:

- wenn eine Transaktion auf einen Neustart wartet, werden die bereitgestellten Dateien automatisch getauscht, bevor zygote startet, und der Nutzer findet sich einfach vollständig auf der neuen Version wieder;
- wenn nichts aussteht, kann `boot` einen frischen Zyklus laufen und alles anwenden, einschließlich einer `.so`, in diesem einen Boot, da es bereits pre-zygote läuft.

Mit anderen Worten, eine bereitgestellte `.so` kostet den Nutzer nichts über einen Neustart hinaus, den sie ohnehin machen würden. Sie müssen das zweite Mal auf nichts tippen.

Mit `auto_on_reboot=0` sucht das Modul beim Boot nicht nach Updates, ein bereits bereitgestellter Tausch wird aber trotzdem abgeschlossen: Der Nutzer hat dieses Update angefordert, und sonst würden die Dateien ewig warten.

## Offline beim Boot, ohne den Akku zu leeren

Manchmal will `boot` den Feed prüfen, aber das Gerät hat noch kein Netz. VDLU kann darauf warten, geduldig und günstig, gesteuert durch `boot_retry_minutes` (0 schaltet es ab). Das Warten ist bewusst akkuschonend:

- zwischen Versuchen `sleep`t es einfach, was im Tiefschlaf einfriert, sodass das Gerät normal schläft und der Retry erst fortfährt, sobald das Gerät ohnehin wach ist;
- es hält keinen Wakelock und hält den Engine-Lock nicht, während es wartet, sodass ein manueller Lauf nie blockiert wird;
- vor jedem Versuch prüft es, ob das Netzwerk erlaubt ist, mit einer Kernel-Route-Abfrage, die kein Paket sendet und das Funkmodul nicht weckt;
- es versucht nie einen deterministischen Fehler erneut, wie eine schlechte Signatur oder ein blockiertes Downgrade, nur einen echten Netzwerk-abwesend-Zustand.

Die Manifest-Prüfung selbst wird von der Netzwerkrichtlinie nicht eingeschränkt, sodass du immer erfährst, dass ein Update existiert. Nur der Download wartet darauf, dass die Netzwerkrichtlinie erfüllt ist, und verschiebt sauber, statt zu fehlern.

## Siehe auch

- [[Engine]]: die Transaktion, die Apply-nach-Klasse-Logik und der `boot`-Befehl in voller Länge.
- [[Architecture]]: wo die Engine zwischen dem Producer und der WebUI sitzt.
