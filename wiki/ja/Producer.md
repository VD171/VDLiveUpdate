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

# Producer

**producer** は VDLU の PC / リリース側です。完成したモジュールツリーを、端末が更新元にできる署名付きのコンテンツアドレス方式のフィードに変換する、小さなツール群です。ここにあるものはスマートフォン上で動作しません。これらのツールはリリースマシン上(あるいは、安全な部分については CI 上)で動作します。

ツールは四つあります:

| ツール | 動作環境 | 言語 | 役割 |
|---|---|---|---|
| `vdlu-pack` | PC / CI | python3 | 最終的なモジュールツリーを `manifest.json` + `blobs/<sha256>` に変換する |
| `vdlu-keygen` | PC | sh + openssl | ed25519 署名鍵ペアを生成する |
| `vdlu-sign` | PC | sh + openssl | `key_id` + 署名をマニフェストにその場で注入する |
| `vdlu-gc` | PC | python3 | 公開済みフィードから孤立した blob を削除する(フェイルセーフ) |

リリースフローはリリースごとに一度行う三ステップです: **pack、次に sign、次に publish**。`vdlu-keygen` は一度きりのセットアップで、`vdlu-gc` はフィードが成長したときに実行する保守作業です。producer が出力するすべては [[Feed Format]] に準拠しており、それが端末上のエンジンが消費するものです。

---

## vdlu-pack

`vdlu-pack` は、**あなたの `.zip` が配布するそのツリー**(ビルドが独自のホワイトリストと ABI の枝刈りを適用した後の最終ツリー)を受け取り、それに対するフィードを生成します。

```sh
vdlu-pack <module_tree_dir> <out_dir> <module_id> <version> \
          [--version-name v1.0.6] [--channel stable] [--prev ./prev/manifest.json]
```

`<out_dir>` に二つのものを書き込みます:

- `manifest.json`: ターゲットツリーの完全な記述(各ファイルの `sha256`、`size`、`mode`、encoding、再起動クラスを含む)。まだ**未署名**です(`key_id` と `sig` フィールドは空のプレースホルダー)。
- `blobs/<sha256>`(または `blobs/<sha256>.gz`): 異なるファイル内容ごとに一つの blob。

### コンテンツアドレス方式で重複排除する

各 blob は**原本(非圧縮)内容の sha256** によって名付けられます。名前がハッシュであるため、同一の内容は同じ blob に落ち着きます。`vdlu-pack` はまだ存在しない場合にのみ blob を書き込むので:

- 変更のなかったファイルは同じ blob 名を保ち、再書き込みも再プッシュもされません。
- 内容が同一の異なる二つのファイルは一つの blob を共有します。
- 元に戻されたファイルは、以前からそこにあった blob を再利用します。

したがって公開は**構造上、増分的**です。リリースをまたいで `blobs/` は増える一方で、本当に新しい内容だけが追加されます。端末は同じハッシュで取得するので、まだ持っていない blob だけをダウンロードします。

### 圧縮(`enc` フィールド)

各ファイルについて、`vdlu-pack` は blob の保存方法を決めます:

- `gz` ファイルが少なくとも 4096 バイトで**かつ** gzip(決定的な `-9 -n`)が少なくとも 10 パーセントを節約する場合。
- `raw` それ以外(通信路上の gzip がすでにカバーする小さなファイル、またはすでに圧縮できないデータ)。
- ビルドホストに `gzip` がない場合、すべては `raw` で保存されます。パッキングがこれで失敗することは決してありません。

マニフェストの `sha256` は**常に**原本内容のものです。`enc` はその blob がたまたまどう保存されているかを示すにすぎません。端末は `gz` blob を toybox の `gunzip` で展開し、その後ハッシュを原本と照合します。

### 再起動クラスと安全性

`vdlu-pack` はまた、各ファイルにそのパスから導出した再起動 `class`(`live`、`soft`、`reboot`)をタグ付けするので、エンジンは何を再起動なしで適用でき、何をステージングすべきかを知ります。ルールと端末が各クラスで行うことは [[Reboot Handling]] で扱います。

`vdlu-pack` があえて**行わない**ことがいくつかあります:

- シンボリックリンクを辿りません(警告付きでスキップするので、システムファイルへのリンクのようなツリー外の内容が blob に漏れ込むことは決してありません)。
- 非通常ファイル(ディレクトリ、fifo、デバイス)をスキップします。
- `built` タイムスタンプについて `SOURCE_DATE_EPOCH` を尊重するので、マニフェストは再現可能です。
- 固定された一連のパスをフィードから完全に除外します(トラストルート、インストーラのスキャフォールディング、その他いくつか)。完全なリストと、それぞれが除外される理由は [[Feed Format]] にあります。

### `delete[]` リスト

`--prev <previous manifest.json>` を渡すと、`vdlu-pack` は `delete[]` を計算します。前のリリースには存在したが今回のリリースでは消えたパスで、端末がそれらを削除して孤立物を残さないようにするためのものです。フォルダになったファイル、ファイルになったフォルダ、リンクになったファイルは、どの端末も適用できないため拒否されます。除外されたパスは、前のマニフェストに現れていたとしても、決して削除として出力されません(正確な意味論は [[Feed Format]] を参照)。

---

## vdlu-keygen

一度きりのステップです。`vdlu-keygen` はあなたのフィード用の ed25519 署名鍵ペアを作成します。

```sh
vdlu-keygen <id> <out_dir>
```

三つのファイルを書き込みます:

| ファイル | 内容 | 置き場所 |
|---|---|---|
| `<id>.pem` | **秘密**署名鍵(mode `0600`) | リリースマシンに留める。決して外に出さない。 |
| `<id>.pub` | PEM 形式の公開鍵 | PC 側のツール専用 |
| `<id>.pub.raw` | **生の 32 バイト**としての公開鍵 | モジュールの端末上キーリングエントリとして配布 |

生の 32 バイト公開鍵が、端末の検証器が読むものです(端末は `openssl` を持たないので、PEM を読めません)。`<id>.pub.raw` をモジュールに `vdlu/keyring/<id>.pub` として埋め込みます。PEM は PC 側での利用専用です。この分離と鍵のローテーションの仕組みは [[Security and Trust Model]] で説明されています。

> **複数鍵のキーリングは `key_id` を固定しなければなりません。** モジュールのキーリングが複数の鍵を同梱する場合(たとえばリリース鍵に加えて、より低信頼のフィンガープリントフィード鍵)、エンジンはどれがモジュール更新に署名してよいかを推測しません。`key_id` 設定を、更新への署名を許された鍵、あるいはローテーション期間中はカンマ区切りの複数の鍵に設定してください。単一鍵のキーリングは自動的に固定され、設定は不要です。これはモジュール更新の許可リストであり、[[Security and Trust Model]] で扱われています。

> 秘密の `.pem` は、システム全体で唯一の秘密情報です。すべての端末から遠ざけ、あらゆるリポジトリの push から外しておいてください。下記の CI の注記を参照してください。

---

## vdlu-sign

`vdlu-sign` は、`vdlu-pack` が生成した未署名のマニフェストを受け取り、**その場で**署名します。

```sh
vdlu-sign <manifest.json> <privkey.pem> <key_id>
```

`key_id` フィールドを設定し、マニフェストの正準形を計算し、ed25519 署名(base64)を `sig` フィールドに書き込みます。署名はマニフェストの厳密なバイト変換に対するものなので、端末上に JSON ライブラリがなくても、PC と端末が正確に同じ署名対象バイト列を導出します。その変換(**正準化**)はこの形式で最も重要な不変条件であり、[[Feed Format]] に完全に文書化されています。

秘密鍵はここ、あなたのマシン上でのみ読まれ、そこから離れることは決してありません。

### 署名鍵は CI から外れている

これは意図的な設計上のポイントです。CI は `vdlu-pack` を実行して、完全に有効な**鍵なしベースライン**(未署名のシードマニフェスト。[[Feed Format]] を参照)を生成できるので、新規インストールは CI が秘密鍵に触れることなく「current」として誕生します。公開されるフィードの実際の署名は、あなたがローカルで `vdlu-sign` を使って行います。こうして署名鍵は 100 パーセント CI の外にあり、あなたが手作業で公開するフィードだけが署名されます。

---

## vdlu-gc

blob はコンテンツアドレス方式で不変なので、`blobs/` は増える一方です。`vdlu-pack` は追加するだけで、決して削除しません。多くのリリースを経ると、フィード(とそれをホストする Pages サイト)には、もはやどの現行マニフェストも参照しない blob が蓄積します。`vdlu-gc` はそれらの孤立物を削除します。

```sh
vdlu-gc <feed_dir> [--keep-last N] [--keep extra.json ...] [--apply]
```

**保持集合**のマニフェストを構築します。現在の `manifest.json`、加えてバージョン順で直近 `N` 件のアーカイブ済みマニフェスト(デフォルト `N=3`、ロールバックの余地を与える)、加えて `--keep` で指定したもの。保持マニフェストの**いずれにも**参照されない blob は孤立物であり、削除の候補です。保持集合は和集合なので、保持されているどのリリースがまだ必要とする限り blob は残ります。より古い保持バージョンに留まっている端末が取得対象を失うことはありません。

`vdlu-gc` は安全に作られています:

- **デフォルトでドライラン。** `--apply` なしでは、削除する*であろう*ものを出力するだけです。実際に削除するには `--apply` を付けます。
- **フェイルセーフ。** 保持マニフェストが一つも見つからない場合、フィードを空にするリスクを冒す代わりに削除を拒否します。
- **日付ではなく参照による保持。** blob が保持されるのは、保持マニフェストがそれを指しているからであって、タイムスタンプのためでは決してありません。

削除の後、より小さくなったフィードをホストへ push してください。ホストがバッチ書き込みをレート制限する場合は、書き込みを分散させてください。

---

## まとめて組み合わせる

典型的なリリースの、端から端まで:

```sh
# one-time: make a signing key. Keep the .pem off every device and every repo push.
vdlu-keygen release-2026 ./keys

# each release: pack the final shipped tree (post-whitelist, same tree the .zip ships)
vdlu-pack ./module_tree ./out demo 106 --version-name v1.0.6 --channel stable \
          --prev ./prev/manifest.json

# sign the manifest in place (local, private key never leaves your machine)
vdlu-sign ./out/manifest.json ./keys/release-2026.pem release-2026

# publish ./out/{manifest.json,blobs/} to your source (GitHub Pages, rsync, ...).
# occasionally: prune orphan blobs
vdlu-gc ./feed --keep-last 3            # dry-run first
vdlu-gc ./feed --keep-last 3 --apply    # then delete
```

VDLU をモジュールに導入する完全な作業例は [[Quick Start]] を参照してください。producer が出力するすべての通信路上の形については [[Feed Format]] を参照してください。鍵の取り扱いの背後にある理由と、何がフィードから外されるかについては [[Security and Trust Model]] を参照してください。
