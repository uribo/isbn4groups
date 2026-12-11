# Copilot への指示（isbn4groups）

ISBN-13 の日本語グループ（978-4）の出版者一覧を作り、pins のボード（`data-raw/`）と公開中の Google Sheets で配布する repo。正本は `data-raw/publisher.R` の `tribble()` で、R（renv）で検査と書き出しを行う。収録率は `data-raw/marc-coverage.R` が国立国会図書館の JAPAN/MARC から集計し、`data-raw/readme-coverage.R` が README に反映する。手順と規約の詳細は `AGENTS.md` にある。

**指摘は日本語で書く。**

## この repo で優先して見てほしいこと

- **README の数値が、集計の出力・JPO の登録数・pin と一致しているか。** 出力は `data-raw/marc-coverage/coverage.csv`、登録数は `data-raw/jpo-registered.csv` にある。README の `<!-- 名前:start -->` と `<!-- 名前:end -->` の間は `readme-coverage.R` が作るので、手で書き換えた差分があれば指摘する。
- **出版者の行を足し引きしたとき**: `pointblank::row_count_match(count = ...)` の数が `df_publisher` の行数と合っているか。pin の新しい版（`data-raw/isbn-group4-publisher/<version>/` と `_pins.yaml`）が同じ PR に含まれているか。
- **出版者記号の扱い**: 記号は文字列として扱う。CSV を読むときに型の推定で先頭の 0 が消える経路（`pins::pin_read()`、`colClasses` を指定しない `read.csv()`）が無いか。記号の桁数と 978-4 の範囲が合っているか。
- **現存しない出版者**: `name` の先頭の `_` を外す・付ける変更に、経緯のコメントがあるか。
- **fail-loud の後退**: pointblank の検査を外す・緩める、取得や読み込みの失敗を握り潰す、`NA` を黙って落として分母を変える変更。
- **外部への書き込み**: `update-sheet.R`（公開中の Google Sheets を上書きする）を CI や他のスクリプトから呼んでいないか。ワークフローが secret をログに出していないか。
- **JAPAN/MARC の扱い**: `data-raw/marc-coverage/by_code.csv` をコミットしていないか（gitignored の運用）。README の出典の行が消えていないか。

## 指摘しなくてよいこと

- **Markdown 散文のハードラップ**。段落・リスト項目は 1 行で書いて soft-wrap させる規約なので、行が長いことを問題として挙げない。
- **フォーマット**。R は air formatter に従う。`tribble()` は air の対象外で、列は手で揃えている。
- 日本語の文体・語尾の統一。
- ロックファイル: `renv.lock`、`renv/activate.R`、`uv.lock`。
- pins の生成物: `data-raw/isbn-group4-publisher/` の中身と `data-raw/_pins.yaml`。
- README 冒頭の出版者の表は抜粋なので、全件と一致しないことは問題にしない。

## 記法の規約

- コミットメッセージは Conventional Commits。type は feat / fix / docs / build / refactor / chore / style、データの変更は scope `data`（`fix(data):` など）。
- R の関数は `pkg::fun()` で呼び、パイプは `|>`。

## 触れない方が良いもの

- `df_publisher` の法人番号・正式名・URL・出版者記号の値。推測で値を提案・補完しない（確かめた値だけを人が入れる）。
- `data-raw/jpo-registered.csv` の値。JPO の公表値の写しで、出典の更新に合わせて人が書き換える。
- `data-raw/marc-coverage/coverage.csv`。スクリプトの出力なので、値を手で直す提案をしない。
