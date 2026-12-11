# Rewrite the coverage section of README.md from data-raw/jpo-registered.csv,
# the pin and data-raw/marc-coverage/coverage.csv.
# Each generated block sits between "<!-- name:start -->" and
# "<!-- name:end -->"; the text outside the markers is kept as it is.

readme_path <- here::here("README.md")

fmt_int <- function(x) formatC(as.numeric(x), format = "d", big.mark = ",")
fmt_pct <- function(x) {
  dplyr::if_else(x == 100, "100%", sprintf("%.1f%%", x))
}
fmt_date <- function(x) {
  d <- as.Date(x)
  sprintf(
    "%d年%d月%d日",
    as.integer(format(d, "%Y")),
    as.integer(format(d, "%m")),
    as.integer(format(d, "%d"))
  )
}
# "jmo202146" -> "2021年第46週"
fmt_release <- function(x) {
  sprintf("%s年第%d週", substr(x, 4, 7), as.integer(substr(x, 8, 9)))
}

md_table <- function(df, align) {
  row <- function(x) paste0("|", paste(x, collapse = "|"), "|")
  c(
    row(names(df)),
    row(dplyr::if_else(align == "l", ":--", "--:")),
    purrr::pmap_chr(df, \(...) row(c(...)))
  )
}

replace_block <- function(lines, name, new) {
  start <- which(lines == paste0("<!-- ", name, ":start -->"))
  end <- which(lines == paste0("<!-- ", name, ":end -->"))
  if (length(start) != 1L || length(end) != 1L || start > end) {
    stop("README.md needs one pair of markers for ", name, ".")
  }
  c(lines[seq_len(start)], new, lines[end:length(lines)])
}

df_jpo <-
  utils::read.csv(
    here::here("data-raw", "jpo-registered.csv"),
    colClasses = "character"
  )
# This script runs without publisher.R, so check the rows here as well.
stopifnot(
  "jpo-registered.csv needs exactly one row for each of 2 to 7 and single" = identical(
    sort(df_jpo$code_length),
    sort(c(as.character(2:7), "single"))
  )
)
jpo_as_of <- unique(df_jpo$as_of)
stopifnot(length(jpo_as_of) == 1L)

df_coverage <-
  utils::read.csv(
    here::here("data-raw", "marc-coverage", "coverage.csv"),
    colClasses = "character"
  )
generated_on <- unique(df_coverage$generated_on)
stopifnot(length(generated_on) == 1L)

# pin_read() drops the leading zeros of codes, so read the CSV as character.
df_table_codes <-
  pins::board_folder(here::here("data-raw")) |>
  pins::pin_download("isbn-group4-publisher") |>
  utils::read.csv(colClasses = "character", fileEncoding = "UTF-8") |>
  dplyr::filter(!startsWith(name, "_")) |>
  dplyr::distinct(code) |>
  dplyr::count(code_length = as.character(nchar(code)), name = "n_table")

df_jpo_table <-
  df_jpo |>
  dplyr::filter(code_length != "single") |>
  dplyr::left_join(df_table_codes, by = "code_length") |>
  dplyr::mutate(
    n_registered = as.integer(n_registered),
    n_table = dplyr::coalesce(n_table, 0L)
  )

block_jpo <- c(
  paste0(
    "桁ごとの出版者記号の数を、日本図書コード管理センターの",
    "[出版者記号登録数](https://jpo.or.jp/business/business01.html)",
    "（",
    fmt_date(jpo_as_of),
    "現在）と比べたものです。",
    "本表の数は、現存する出版者（`name` が `_` で始まらない行）の",
    "出版者記号から重複を除いて数えました（",
    fmt_date(generated_on),
    "時点）。",
    "グループ会社が同じ記号を使う例があるため、行数とは一致しません。"
  ),
  "",
  md_table(
    tibble::tibble(
      `桁` = df_jpo_table$code_length,
      `登録数` = fmt_int(df_jpo_table$n_registered),
      `本表` = fmt_int(df_jpo_table$n_table),
      `収録率` = fmt_pct(100 * df_jpo_table$n_table / df_jpo_table$n_registered)
    ),
    align = c("l", "r", "r", "r")
  ),
  "",
  paste0(
    "シングルコード（登録数",
    fmt_int(df_jpo$n_registered[df_jpo$code_length == "single"]),
    "）は収録していません。"
  )
)

block_marc_table <- md_table(
  tibble::tibble(
    `桁` = dplyr::if_else(
      df_coverage$digits == "all",
      "計",
      df_coverage$digits
    ),
    `記号の数` = fmt_int(df_coverage$codes_in_marc),
    `うち本表にある` = fmt_int(df_coverage$codes_in_table),
    `レコード数` = fmt_int(df_coverage$records),
    `収録率` = fmt_pct(as.numeric(df_coverage$pct_active))
  ),
  align = c("l", "r", "r", "r", "r")
)

block_marc_credit <- paste0(
  "出典：国立国会図書館書誌データ（JAPAN/MARC、",
  fmt_release(unique(df_coverage$marc_from)),
  "から",
  fmt_release(unique(df_coverage$marc_to)),
  "までの提供分。",
  fmt_date(generated_on),
  "に集計）をもとに作成"
)

readme <- readLines(readme_path, encoding = "UTF-8")
readme <- replace_block(readme, "jpo", block_jpo)
readme <- replace_block(readme, "marc-table", block_marc_table)
readme <- replace_block(readme, "marc-credit", block_marc_credit)
writeLines(readme, readme_path, useBytes = TRUE)
