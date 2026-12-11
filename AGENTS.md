# isbn4groups

ISBN-13 の日本語グループ（978-4）の出版者一覧を作り、pins のボード（`data-raw/`）と公開中の Google Sheets で配布するリポジトリ。Claude Code は `CLAUDE.md` からこのファイルを読み込む。

## 構成

- `data-raw/publisher.R`: 出版者一覧の正本。`tibble::tribble()` の表を手で編集し、検査と pins への書き出しを行う。外部へは書き込まない
- `data-raw/update-sheet.R`: 公開中の Google Sheets を pin の CSV で上書きする。publisher.R を読み込まず、pin を読む
- `data-raw/marc-coverage.R`: JAPAN/MARC（国立国会図書館の書誌データ）のレコードを出版者記号ごとに数え、pin を読んで本表と突き合わせる。桁別の収録率（冊数で重み付け）を `data-raw/marc-coverage/coverage.csv` に、記号ごとの集計を `by_code.csv`（gitignored）に書き出す。入力は uribo/2403marc_python の parquet
- `data-raw/readme-coverage.R`: README の「収録状況」の表・基準日・出典の行を、`jpo-registered.csv`、pin、`coverage.csv` から作り直す。対象は `<!-- 名前:start -->` と `<!-- 名前:end -->` で挟んだ範囲で、目印の中は手で編集しない
- `data-raw/jpo-registered.csv`: JPO の桁別の出版者記号登録数と基準日。publisher.R の検査と README の表が読む
- `.github/workflows/coverage.yml`: 収録率を集計し直し、`coverage.csv` と README を更新する PR を出す（下記）
- `data-raw/_pins.yaml`、`data-raw/isbn-group4-publisher/<version>/`: `pins::pin_write()` と `pins::write_board_manifest()` が生成する。手で編集しない
- `README.md`: 列の説明と読み込み例。先頭の表は抜粋
- `renv.lock`（R 4.6.2、renv 1.3.1）、`pyproject.toml` / `uv.lock`（Python は README の読み込み例の確認用で、Python のコードは無い）

## 出版者を追加・修正する

1. `df_publisher` の `tribble()` に行を足す。列は `houjin_bangou`（法人番号 13 桁）、`code`（出版者記号 2〜7 桁。複数あれば `c()`）、`name`（略称）、`name_full`（正式名）、`url`。不明な値は `NA_character_`
2. 現存しない・記号が取り消された出版者は、既存の行に倣って `name` の先頭に `_` を付ける。経緯はその行の上にコメントで残す
3. 行数の検査 `pointblank::row_count_match(count = 1049L)` の数を、追加後の `df_publisher` の行数に更新する。更新し忘れると検査で止まる
4. 検査までを実行して通ることを確かめる（下記）

## 実行

- 検査だけ（外部へ書き込まない）: `Rscript -e 'src <- readLines("data-raw/publisher.R"); eval(parse(text = src[seq_len(grep("^# output", src) - 1L)]))'`
    - 検査は pointblank で、行数、法人番号が 13 桁の数字であること、`name` が空でないこと、`url` が `http(s)://` で始まること、出版者記号が 2〜7 桁の数字であること、978-4 の範囲（2 桁 00–19、3 桁 200–699、4 桁 7000–8499、5 桁 85000–89999、6 桁 900000–949999、7 桁 9500000–9999999）に入ることを見る。さらに、現存する出版者の記号を重複を除いて桁ごとに数え、JPO の登録数を超えないことと、2 桁の 20 個がすべてそろっていることを見る。登録数は `data-raw/jpo-registered.csv` にある（出典は https://jpo.or.jp/business/business01.html ）。JPO が登録数を更新したら、この CSV の値と `as_of` を書き換える。失敗の表示はどの行かを示さないので、止まったら該当の条件で `df_publisher_long` を絞って探す
- 検査と pins への書き出し: `Rscript data-raw/publisher.R`
    - `pins::pin_write()` はデータが変わったときだけ新しい版のディレクトリを作り、前の版を消す（`board_folder()` の既定は版を残さない）。変わっていなければ書き込みを飛ばす。新しい版ができたら、生成物もデータの変更と同じコミットに含める
- JAPAN/MARC での収録率の集計: `MARC_PARQUET_DIR=<2403marc_python の data/> Rscript data-raw/marc-coverage.R`（約 40 秒）
    - 出力の `by_code.csv` は記号ごとに 1 行で、`status`（`active` / `defunct` / `absent`）とレコード数を持つ。最も多い出版者名とその割合、本表の名前と一致するか（`name_match`）も持つ
    - 出版者名は 2021 年以降に刊行されたレコードから選ぶ。旧社名より現在の社名が出やすくするためである
    - `coverage.csv` は README の「収録状況」の数字の根拠なので、コミットする。集計し直したら `Rscript data-raw/readme-coverage.R` で README を作り直し、同じコミットに含める
    - `by_code.csv` はコミットしない。入力が毎週増え、1 分足らずで作り直せるためである。本表に足す名前は、この出力を手がかりに人が確かめて決める
    - どちらの出力にも入力の版（`marc_from` / `marc_to`、2403marc_python のコミット SHA、pin の版）が入る
    - JAPAN/MARC は無償で使えるが、出典と加工したことを書く条件がある（https://www.ndl.go.jp/data/data_service/quickguide#use ）。README の出典の行は readme-coverage.R が提供分の範囲と集計日から作る
    - 入力の 2403marc_python は浅い取得（`--depth`）だと止まる。`data/` を最後に変えたコミットを記録するため、履歴の要る `--filter=blob:none` で取得する
- 収録率の自動更新（`.github/workflows/coverage.yml`）: 動くのは次の 3 つのとき。毎週火曜 10:00（JST）、手動で実行したとき、本表・JPO の登録数・集計のスクリプトを main に push したとき
    - 定期実行では、2403marc_python の `data/` の最新のコミットと pin の版を `coverage.csv` の記録と比べる。両方が記録と同じなら何もしない
    - 変わっていれば集計し直し、`auto/coverage` ブランチから PR を出す。マージはユーザーが行う
    - Secrets に `MARC_REPO_TOKEN` が要る。2403marc_python の Contents を読むだけの fine-grained トークンである
    - リポジトリの設定で「GitHub Actions に PR の作成を許可する」を有効にする
    - GitHub は公開リポジトリで 60 日間コミットが無いと定期実行を止める。止まったら Actions の画面から有効にし直す
- **Google Sheets の更新（`data-raw/update-sheet.R`）は公開中のシートを上書きし、ブラウザでの OAuth 認証も要る。エージェントは実行せず、ユーザーに依頼する。** 先に publisher.R で pin を更新し、コミットしてから依頼する
    - pin の CSV は `pins::pin_read()` で読むと型の推定で出版者記号の先頭の 0 が消える（`"00"` → `0`）。update-sheet.R は `pin_download()` で取った CSV を全列文字列として読む

## コード規約

- R ファイルを編集したら `air format <file>` を実行する。`air.toml` で `tribble()` を整形の対象から外しているので、表の行は手で揃える
- 関数は `pkg::fun()` で呼ぶ（既存のコードに合わせる）。パイプは `|>`
- Python は uv で扱う（`uv sync`、`uv run python ...`）。poetry は使わない

## 環境

- ロケールは `LC_COLLATE=C` と `LC_TIME=C` に固定する。`Renviron.example` を R の環境ファイル（プロジェクト直下の `.Renviron`、gitignored）へコピーする。`LC_ALL` は使わない
- エージェントは `.Renviron` を読まない・書かない（認証情報のファイル扱い）。作成と変更はユーザーが行う
- パッケージは renv で管理する。lockfile は `data-raw/` の R スクリプトが使うパッケージとその依存だけを記録する（暗黙の snapshot）。パッケージを足したら `renv::install()` → `renv::snapshot()` で記録し、`renv::status()` が揃っていることを確かめる

## 外部への書き込み

Google Sheets の更新と `git push` は、ユーザーの許可を得てから行う。
