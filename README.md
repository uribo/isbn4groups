ISBN-13における日本語での出版物に関するさまざまなデータ
=================

出版物に関するデータを収集し、csv形式と[Google Sheets上](https://docs.google.com/spreadsheets/d/1K0wVDUy4PMAHVdqh3S61VliXeZxwhWpfZLrmbJ4qZiU/edit?usp=sharing)で提供しています。
データの追加や修正を歓迎します。

[pins](https://github.com/rstudio/pins-r)を使ってR、Pythonで簡単に読み込むことができます。

## 出版社の一覧

- `houjin_bangou`: 法人番号
- `code`: 出版者記号(2~7桁)
- `name`: 出版者名（略称）
- `name_full`: 出版者名（社名・組織名）
- `url`: 出版者のURL

|houjin_bangou |code |name         |name_full            |url                            |
|:-------------|:----|:------------|:--------------------|:------------------------------|
|6010001010826 |00   |岩波書店     |株式会社岩波書店     |https://www.iwanami.co.jp      |
|5011101026036 |01   |旺文社       |株式会社旺文社       |https://www.obunsha.co.jp      |
|8010001115053 |02   |朝日新聞出版 |株式会社朝日新聞出版 |https://publications.asahi.com |
|1011101004375 |03   |偕成社       |株式会社偕成社       |https://www.kaiseisha.co.jp    |
|2010001163289 |04   |KADOKAWA     |株式会社KADOKAWA     |https://www.kadokawa.co.jp     |
|8011001034383 |04   |プレビジョン |株式会社プレビジョン |http://www.spoon01.com         |

`pin_read()` で読むと列の型が推定され、出版者記号の先頭の0が消えます（`00` → `0`）。法人番号も数値になります。次の例のように、`pin_download()` で取得したcsvをすべての列を文字列として読み込んでください。

### R

```r
pins::board_folder("data-raw") |>
  pins::pin_download("isbn-group4-publisher") |>
  read.csv(colClasses = "character", fileEncoding = "UTF-8")
```

### Python

```python
import pandas as pd
from pins import board_folder

board = board_folder("data-raw")
path = board.pin_download("isbn-group4-publisher")[0]
pd.read_csv(path, dtype=str, keep_default_na=False, na_values=["NA"])
```

## 収録状況

桁ごとの出版者記号の数を、日本図書コード管理センターの[出版者記号登録数](https://jpo.or.jp/business/business01.html)（2024年3月31日現在）と比べたものです。本表の数は、現存する出版者（`name` が `_` で始まらない行）の出版者記号から重複を除いて数えました（2026年12月12日時点）。グループ会社が同じ記号を使う例があるため、行数とは一致しません。

|桁 |登録数 |本表 |収録率 |
|:--|------:|----:|------:|
|2  |20     |20   |100%   |
|3  |265    |198  |75%    |
|4  |930    |310  |33%    |
|5  |3,378  |441  |13%    |
|6  |16,689 |484  |2.9%   |
|7  |13,932 |50   |0.4%   |

シングルコード（登録数1,459）は収録していません。

記号の数で見た収録率は低いものの、本表には刊行点数の多い出版者が多く含まれるため、冊数で見ると大半の書籍の出版者を引けます。国立国会図書館の全国書誌データ（JAPAN/MARC）のうち、ISBNを持つ図書のレコードを出版者記号ごとに数え、記号が本表にあるレコードの割合を求めました。集計は [data-raw/marc-coverage.R](data-raw/marc-coverage.R) で行い、結果は [data-raw/marc-coverage/coverage.csv](data-raw/marc-coverage/coverage.csv) にあります。

|桁 |記号の数 |うち本表にある |レコード数 |収録率 |
|:--|-------:|------------:|---------:|-----:|
|2  |20      |20           |354,652   |100%  |
|3  |261     |203          |380,170   |96.4% |
|4  |794     |306          |295,022   |75.2% |
|5  |2,133   |426          |162,822   |44.8% |
|6  |5,547   |410          |60,246    |17.6% |
|7  |3,312   |22           |8,272     |1.2%  |
|計 |12,067  |1,387        |1,261,184 |81.4% |

記号の数は、JAPAN/MARCのレコードに現れたものです。収録率は、現存する出版者の記号を持つレコードの割合です。

出典：国立国会図書館書誌データ（JAPAN/MARC、2021年第1週から2026年第46週までの提供分。2026年12月12日に集計）をもとに作成

## ライセンス

リポジトリ中のコードは[MITライセンス](https://opensource.org/licenses/MIT)の下に提供します。
csvデータは[クリエイティブ・コモンズ 表示 - 非営利 - 継承 4.0 国際 (CC BY-NC-SA 4.0) ライセンス](https://creativecommons.org/licenses/by-nc-sa/4.0/deed.ja)の下に提供します。
