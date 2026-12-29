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

> **Languages:** [English](../ENGINE.md) · [العربية](../ar/ENGINE.md) · [Čeština](../cs/ENGINE.md) · [Deutsch](../de/ENGINE.md) · [Español](../es/ENGINE.md) · [فارسی](../fa/ENGINE.md) · [Français](../fr/ENGINE.md) · [हिन्दी](../hi/ENGINE.md) · [Bahasa Indonesia](../id/ENGINE.md) · [Italiano](../it/ENGINE.md) · 日本語 · [한국어](../ko/ENGINE.md) · [Nederlands](../nl/ENGINE.md) · [Polski](../pl/ENGINE.md) · [Português](../pt/ENGINE.md) · [Русский](../ru/ENGINE.md) · [Svenska](../sv/ENGINE.md) · [ไทย](../th/ENGINE.md) · [Türkçe](../tr/ENGINE.md) · [Українська](../uk/ENGINE.md) · [Tiếng Việt](../vi/ENGINE.md) · [中文](../zh/ENGINE.md)

---

# VDLU エンジン (`update.sh`)

KSU/Magisk モジュール向けの flashless で増分的な更新クライアント。
`DIFF -> FETCH -> APPLY -> COMMIT` サイクルを再開可能なトランザクションとして実装する。`INTERFACES.md` (収束の
法則) に準拠する。

純粋な POSIX sh (mksh/busybox/toybox)。**SLIM:** 依存するのは toybox (`sha256sum`/`gzip`/`base64`/`date`/`awk`/`sed`/`grep -o`/`find`/`head -c`/`tail -c`/`wc -c`) +
組み込みの `ed25519-mini` (ed25519 検証。**デバイス上に openssl なし**) + 最初の https 更新時に**取得される**静的な
`curl` (WebUI が `fetch()` を行い、Tier-2 に永続化し、`install-tool` が使用**前に**その署名+ハッシュを
検証する) のみ。`file://` は curl を必要としない。`jq` への依存はゼロ。

## 呼び出し

```sh
VDLU_DIR=/data/adb/<mod>/vdlu MODULE_DIR=/data/adb/modules/<mod> MODID=<mod> \
  sh $MODULE_DIR/vdlu/update.sh <cmd>
```

`rc 0` = ok。`rc != 0` = エラー (理由は stderr)。`vdlu-verify` は別のコンポーネントが提供する
(署名は `INTERFACES.md §6`)。エンジンはそれを呼ぶだけ。

| cmd | 動作 |
|---|---|
| `check` | 読み取り専用 DIFF。`{"update":bool,"from":N,"to":M,"fetch":K,"reboot":bool}` を出力する。何も変更しない |
| `run` | フル LIVE サイクル + REBOOT-hard をステージ。`cancel` を尊重する。進捗は `journal.json` に |
| `resume` | 保留中のトランザクション (`target.json`) を現在のフェーズから再開する。冪等。`.so` の swap は**しない** |
| `boot` | pre-zygote モード: resume **+** `staged/*.vdlu-new` を swap する → `PENDING_REBOOT`→`DONE` を閉じる。保留中のトランザクションがなければ、新しいサイクルを実行し、すべて (`.so` を含む) を 1 回の boot で適用する |
| `status` | `journal.json` を出力する (なければ `{"state":"idle"}`) |
| `cancel` | `$VDLU_DIR/cancel` を作成する。進行中の `run` は次の安全地点で停止する |

## 状態機械 (journal.json)

```
DIFFING -> PLANNED -> FETCHING -> FETCHED -> APPLYING -> APPLIED_LIVE -> (PENDING_REBOOT | DONE)
```

`DONE` は**すべて**の再ハッシュが一致したときのみ。REBOOT-hard がステージされていれば ⇒ `PENDING_REBOOT` (偽の
`DONE` には決してしない)。いかなる失敗でも `ERROR`。ただしモジュールは壊さない (適用済みの LIVE ファイルは
`rollback/<v>/` から戻される。「半分適用して嘘をつく」ものはない)。`fetch` フェーズには良性な出口 **`DEFERRED`** もある。
`net_policy` によってダウンロードが延期された (ネットワークが許可されていない)。plan/target は保持され、次の
check/boot で再開する (WebUI はエラーではなく青い情報トースト「waiting for X network」を表示する)。
モジュールの `.zip` が再起動を待っている場合や、モジュールがビジーの場合も `DEFERRED` で終わる。

## 厳格性の保証

- **FETCH:** `net_policy` でゲートされる (any/wifi/mobile。http/https のみ、`file://` は常に対象外)。許可されていない
  ネットワーク ⇒ データを消費せずに `DEFERRED` (再開可能)。欠けているものだけを `<sha>.part` にダウンロードし (curl は
  `--connect-timeout` + `--speed-time` 付きで、決してハングしない)、`gz` を展開し (toybox `gunzip`)、`sha256sum` ==
  manifest をチェックし、アトミックに `blobs/<sha>` へ `mv`。キャッシュ済み+ok の blob はスキップされる。変更のない
  ローカルファイルから blob を seed できる (dedup/オフライン)。**同じ blob で 3 回失敗 = フェーズは何も適用せずに中止する。**
  plan のすべての blob が存在+検証済みになって初めて `FETCHED` になる。ツールチェーンのセットアップ時に、
  解決された TLS 信頼 (CA パス + 可読性、バンドルサイズと証明書数) をログに記録するため、boot 時の curl
  `rc 77` は `boot.log` で自己説明的になり、空のストアと読めないストア (boot の SELinux コンテキストの
  ケース) を区別する。
- **APPLY** (`FETCHED` からのみ): `live`/`soft` → `rollback/<v>/` にバックアップ → `.vdlu-tmp` → `chmod` → 検証 →
  アトミックな `rename`。`reboot` → `staged/<path>.vdlu-new` に実体化する (ライブの inode には触れない)。
  `delete[]` → バックアップ → 削除 (ファイルとリンクのみ。ディレクトリは決して削除しない)。冪等 (既にターゲットのハッシュであるファイルはスキップされ、
  バージョンがモードを変更した場合にモードだけが設定される)。失敗時は適用済みのものを、ファイルごとにコピーと rename で元に戻す。
- **COMMIT:** すべての `live`/`soft` の再ハッシュ。それからのみ `current.json` を書く。ステージされたファイルがあれば ⇒
  `PENDING_REBOOT`。`boot` は `mv -f staged/....vdlu-new $MODULE_DIR/<path>` (pre-zygote) + 再検証 +
  `DONE` を行う。
- **cancel:** ファイルの間 (安全地点) でチェックされる。進行中の `.vdlu-tmp`/`.part` を削除し、`cancel` を削除し、
  journal を再開可能な状態 (`cancelled:true`、`error:null`) にしておく。
- **mkdir-lock `$VDLU_DIR/lock.d`** が直列化する (flock は toybox で動かない。stale 回復は PID による)。
  忍耐強い boot-retry は待機中にロックを保持せず (`acquire_lock_try`+release を試行の間に行う)、wakelock も持たないため、
  バッテリーに優しい。途中でのクラッシュ/ネットワーク/reboot → `resume`/`boot` が続行する。
- `boot` は post-fs-data から pre-zygote で起動される。ステージされたファイルがあるときは、フックが最大 6 秒待つため、
  どのプロセスにもマップされる前に `.so` の swap が終わる。ステージされたものがなければバックグラウンドで実行される。
  忍耐強い boot-retry が働くのは、file 以外 (http) のソースで、**かつ** `boot_retry_minutes>0` の場合だけで、バックグラウンドで実行される。
- **profile=hardened** ⇒ 使用**前に** manifest に対する `vdlu-verify` が必須。失敗 = 中止。ダウングレードはブロック
  (単調なバージョン)。**trusted** ⇒ 検証はベストエフォートだが、すべての blob のハッシュは**常に**チェックされる。
  ここでもダウングレードはブロックされます。戻すには古い `.zip` をインストールします。
- **module-update 鍵の allowlist (両方の profiles):** `verify_manifest` は、`key_id` が設定済みの `key_id` allowlist (INTERFACES §5/§6 参照) にない manifest を、pubkey が選択される前に fail-closed で拒否する。そのため、単に keyring に置かれているだけの信頼の低い鍵 (例: fingerprint-feed の鍵) が flashless root 更新に署名することは決してできない。未設定時はデフォルトで安全: 単一鍵の keyring = その 1 つの鍵のみ。複数鍵の keyring = `key_id` が固定されるまで拒否。
- **信頼アンカー除外 (VDLU#2):** エンジンは取得された plan 内のすべての `vdlu/` パス (`update.sh`、`vdlu-verify`、`verify/*`、`keyring/*`、config) を**無視する**。署名されたフィードがそれらを運んでも、決して取得・適用・削除しない。フィードがデバイス上の検証器や署名鍵をすり替えることは決してできず、信頼アンカーはフルの署名付き再フラッシュによってのみ変わるため、漏洩した単一の署名鍵がネットワーク経由で root を永続化することはできない。
- **ビジー時の延期 (オプトインの `apply_busy_file`):** `apply_busy_file` が設定されていると (ホストモジュールが自身の操作中に touch する絶対パス。例えば実行中のバックアップ)、そのパスが存在する間は APPLY が延期されるため、更新が操作の途中でモジュールファイルをすり替えることは決してない。blob は既に取得済みなので、次のトリガーは再ダウンロードなしに適用する。
- **再起動を待つ `.zip`:** マネージャーはインストールされた `.zip` を `modules_update/<id>` に保持し、次の起動時にバージョンを比較せずにモジュールと置き換える。`run` は最初にこれを確認する。ライブのモジュールと同一 (インストーラがその場で有効化した) ⇒ 削除する。残しておくと更新が取り消されてしまうためである。異なる ⇒ `DEFERRED` となり、更新は再起動後に続行される。
- **古い `.zip` に戻した場合:** 存在せず、`current.json` 以降変更がなく、`vdlu/baseline.json` にも載っていないファイルは、フィード経由で届き、フラッシュで失われたものなので、再び取得される。baseline に載っているファイルはインストーラが削除したものであり、削除されたままになる。
- **lite インストール:** `vdlu/omit` は、その `.zip` が省いているものを列挙する。INTERFACES §3 を参照。
- **サイズ上限:** ファイルあたり 128 MiB (`MAX_FILE_BYTES`) と manifest あたり 2 MiB (`MAX_MANIFEST_BYTES`) で、`update.sh` と `vdlu-verify` の両方で読み込み前に強制される (anti 展開爆弾 / anti-OOM)。
- 優雅に劣化する: バイナリ欠落 / ネットワーク不通 / ディスクフル → stderr に明確なエラー + journal の `state:ERROR`。
  モジュールは壊さない。

## jq なしの JSON 解析

`awk` による gron スタイルのフラット化 (純粋な POSIX: `substr`/`index`/`gsub`/`split`/`printf` + パラメータとして渡される
ローカル変数) が manifest を文字単位でトークン化し、スカラーのリーフごとに 1 行の `path<TAB>value` を出力する
(`files/0/sha256<TAB>ab..`、`version<TAB>6`、`delete/0<TAB>etc/x`)。コンパクト**または**整形済みの
JSON に対して堅牢。`sh` は `grep`/`cut` でそれを消費する。ファイルごとの plan は 2 番目の `awk` で TSV
(`class st mode enc sha size path`) に再構築され、`$VDLU_DIR/plan.tsv` になる。

## 状態ファイル (`$VDLU_DIR` 内、Tier-2)

| ファイル | 役割 |
|---|---|
| `config` | key=value (`source`/`profile`/`channel`/`net_policy`/`key_id`/`apply_busy_file`/`boot_retry_*`/…。INTERFACES §5 参照) |
| `current.json` | ACTIVE バージョンの manifest (diff ベース)。不在 = 一度も更新されていない |
| `target.json` | 進行中トランザクションのピン留め manifest (存在 = アクティブなトランザクション)。`DONE` で `current.json` になる |
| `plan.tsv` / `plan.del` | plan + ファイルごとの進捗 (st) / 削除するパス |
| `journal.json` | WebUI 向けの進捗 (各遷移で再生成される) |
| `blobs/<sha256>` | 検証済みオリジナル内容のキャッシュ。トランザクションが `DONE` になると空にされる |
| `rollback/<version>/<path>` | 上書きされたファイルのバックアップ (undo。最後の 3 つを保持する) |
| `staged/<path>.vdlu-new` | boot での swap を待つ REBOOT-hard |
| `lock.d/` | mkdir-lock (flock は toybox で動かない。stale 回復は PID による) |
| `prop.kept` | `vdlu/omit` が `updateJson` を維持している場合に、インストール済みの `module.prop` が公開されたどの `module.prop` に対応するか |
| `tools/<abi>/curl` | 取得された静的 curl (スリムなブートストラップ)。更新をまたいで永続化する |
| `cancel` | キャンセル要求 |

<!-- doc-footer -->

---

> _このドキュメントは Claude (Anthropic) で生成され、VD171 によって保守されています。修正や改善を歓迎します。[CONTRIBUTING.md](CONTRIBUTING.md) を参照してください。_
