# Count JAPAN/MARC records by ISBN publisher code, to measure how many books
# the publisher table covers and to list codes worth adding or checking.
#
# Input: the parquet partitions of uribo/2403marc_python (data/file=jmo*/),
# given by the MARC_PARQUET_DIR environment variable.
# Output, in data-raw/marc-coverage/:
# - coverage.csv: coverage by number of digits. Committed, as the source of
#   the figures in README.md.
# - by_code.csv: one row per code (gitignored). The input grows every week
#   and the script reruns in under a minute, so it is rebuilt when needed.
# Both record the versions of their inputs (JAPAN/MARC releases, commit of
# 2403marc_python, version of the pin).
#
# JAPAN/MARC is free to use, with a credit and a note that it was processed:
# https://www.ndl.go.jp/data/data_service/quickguide#use

marc_dir <- Sys.getenv("MARC_PARQUET_DIR")
if (!nzchar(marc_dir) || !dir.exists(marc_dir)) {
  stop("Set MARC_PARQUET_DIR to the data/ directory of 2403marc_python.")
}
out_dir <- here::here("data-raw", "marc-coverage")
dir.create(out_dir, showWarnings = FALSE)

# Versions of the inputs, so that an output can be traced to what made it.
# The commit is the last one that changed the parquet files, not HEAD, so
# that changes to the code of 2403marc_python do not look like new data.
git_marc <- function(...) {
  system2("git", c("-C", marc_dir, ...), stdout = TRUE)
}
if (identical(git_marc("rev-parse", "--is-shallow-repository"), "true")) {
  stop(
    "MARC_PARQUET_DIR is in a shallow clone, which hides the last commit ",
    "that changed data/. Clone with --filter=blob:none instead of --depth."
  )
}
marc_commit <- paste0(
  git_marc("log", "-1", "--format=%H", "--", "."),
  if (length(git_marc("status", "--porcelain", "--", ".")) > 0L) "-dirty"
)

# Names are chosen from books published since the first year of the MARC
# releases, so that old imprints of renamed publishers do not win.
recent_from <- 2021L

pub_fields <- c(paste0("var_264", c("", paste0("_", 1:6))), "var_260")

read_marc_part <- function(path) {
  columns <- c("var_020", pub_fields)
  present <- intersect(columns, nanoparquet::read_parquet_schema(path)$name)
  df <-
    nanoparquet::read_parquet(path, col_select = present) |>
    tibble::as_tibble()
  df[setdiff(columns, present)] <- NA_character_
  df$file <- sub("^file=", "", basename(dirname(path)))
  df[c("file", columns)]
}

subfield <- function(x, code) {
  value <- stringr::str_match(x, paste0("\\|", code, " ([^|]*)"))[, 2]
  value <- stringr::str_remove(stringr::str_trim(value), "[\\s,;:/.]+$")
  dplyr::if_else(value == "", NA_character_, value)
}

# Publisher codes in group 978-4 are prefix-free: the number of digits is
# determined by the numeric range the code falls in (00-19, 200-699,
# 7000-8499, 85000-89999, 900000-949999, 9500000-9999999).
# `body` is the 8 digits after 978-4 and before the check digit.
publisher_code <- function(body) {
  dplyr::case_when(
    as.integer(substr(body, 1, 2)) <= 19L ~ substr(body, 1, 2),
    as.integer(substr(body, 1, 3)) <= 699L ~ substr(body, 1, 3),
    as.integer(substr(body, 1, 4)) <= 8499L ~ substr(body, 1, 4),
    as.integer(substr(body, 1, 5)) <= 89999L ~ substr(body, 1, 5),
    as.integer(substr(body, 1, 6)) <= 949999L ~ substr(body, 1, 6),
    .default = substr(body, 1, 7)
  )
}

# Fold variants such as "PHP 研究所" / "PHP研究所" and "KADOKAWA" / "Kadokawa"
publisher_key <- function(x) {
  x |>
    stringi::stri_trans_nfkc() |>
    stringi::stri_trans_tolower() |>
    stringr::str_remove_all("[\\s・･.]")
}

parts <- Sys.glob(file.path(marc_dir, "file=jmo*", "part-0.parquet"))
df_marc <-
  parts |>
  purrr::map(read_marc_part) |>
  purrr::list_rbind() |>
  dplyr::mutate(rec_id = dplyr::row_number())

# The first publication field with |b gives the publisher, and the first one
# with a year in |c gives the year.
pub_b <- purrr::map(df_marc[pub_fields], subfield, code = "b")
pub_c <- purrr::map(df_marc[pub_fields], \(x) {
  as.integer(stringr::str_extract(subfield(x, "c"), "\\d{4}"))
})
df_record <-
  df_marc |>
  dplyr::mutate(
    publisher = dplyr::coalesce(!!!unname(pub_b)),
    pub_year = dplyr::coalesce(!!!unname(pub_c))
  ) |>
  dplyr::select(rec_id, file, var_020, publisher, pub_year)

# Valid ISBNs are in |a; |z holds cancelled ones. One vote per record and
# code, so that a set ISBN and its volume ISBNs are not counted twice.
df_record_code <-
  df_record |>
  dplyr::mutate(isbn = stringr::str_match_all(var_020, "\\|a ([0-9Xx-]+)")) |>
  dplyr::mutate(isbn = purrr::map(isbn, \(m) m[, 2])) |>
  tidyr::unnest_longer(isbn) |>
  dplyr::mutate(
    digits = toupper(stringr::str_remove_all(isbn, "-")),
    isbn13 = dplyr::case_when(
      nchar(digits) == 13L ~ digits,
      nchar(digits) == 10L ~ paste0("978", digits)
    )
  ) |>
  dplyr::filter(startsWith(isbn13, "9784")) |>
  dplyr::mutate(body = substr(isbn13, 5, 12)) |>
  pointblank::col_vals_regex(columns = body, regex = "^[0-9]{8}$") |>
  dplyr::mutate(code = publisher_code(body)) |>
  dplyr::distinct(rec_id, code, file, publisher, pub_year) |>
  dplyr::mutate(publisher_key = publisher_key(publisher))

# Each name variant (by key) is shown in its most frequent spelling.
df_name <-
  df_record_code |>
  dplyr::filter(!is.na(publisher_key)) |>
  dplyr::count(code, publisher_key, publisher, name = "n_spelling") |>
  dplyr::slice_max(
    n_spelling,
    n = 1,
    by = c(code, publisher_key),
    with_ties = FALSE
  ) |>
  dplyr::select(code, publisher_key, publisher) |>
  dplyr::left_join(
    df_record_code |>
      dplyr::filter(!is.na(publisher_key)) |>
      dplyr::summarise(
        n_name = dplyr::n(),
        n_name_recent = sum(pub_year >= recent_from, na.rm = TRUE),
        .by = c(code, publisher_key)
      ),
    by = c("code", "publisher_key")
  )

df_top_name <-
  df_name |>
  dplyr::arrange(dplyr::desc(n_name_recent), dplyr::desc(n_name)) |>
  dplyr::summarise(
    top_name = dplyr::first(publisher),
    top_key = dplyr::first(publisher_key),
    n_top = dplyr::first(n_name),
    n_top_recent = dplyr::first(n_name_recent),
    n_name_variants = dplyr::n(),
    .by = code
  )

# pin_read() drops the leading zeros of codes, so read the CSV as character.
df_table <-
  pins::board_folder(here::here("data-raw")) |>
  pins::pin_download("isbn-group4-publisher") |>
  utils::read.csv(colClasses = "character", fileEncoding = "UTF-8") |>
  tibble::as_tibble() |>
  dplyr::summarise(
    table_names = paste(name, collapse = " / "),
    table_keys = list(publisher_key(sub("^_", "", name))),
    status = dplyr::if_else(all(startsWith(name, "_")), "defunct", "active"),
    .by = code
  )

df_by_code <-
  df_record_code |>
  dplyr::summarise(
    n_records = dplyr::n(),
    n_recent = sum(pub_year >= recent_from, na.rm = TRUE),
    last_file = max(file),
    .by = code
  ) |>
  dplyr::left_join(df_top_name, by = "code") |>
  dplyr::left_join(df_table, by = "code") |>
  dplyr::mutate(
    digits = nchar(code),
    status = dplyr::coalesce(status, "absent"),
    # Share of the top name, among recent books when there are any
    top_share = dplyr::if_else(
      n_recent > 0L,
      n_top_recent / n_recent,
      n_top / n_records
    ),
    name_match = purrr::map2_lgl(table_keys, top_key, \(keys, top) {
      if (is.null(keys) || is.na(top)) {
        return(NA)
      }
      any(stringr::str_detect(top, stringr::fixed(keys))) ||
        any(stringr::str_detect(keys, stringr::fixed(top)))
    })
  ) |>
  dplyr::select(
    code,
    digits,
    status,
    n_records,
    n_recent,
    last_file,
    top_name,
    top_share,
    n_name_variants,
    table_names,
    name_match
  ) |>
  dplyr::arrange(dplyr::desc(n_records))

# Coverage weighted by records: the share of books whose code is in the table
summarise_coverage <- function(df) {
  dplyr::summarise(
    df,
    codes_in_marc = dplyr::n(),
    codes_in_table = sum(status != "absent"),
    records = sum(n_records),
    pct_active = round(
      100 * sum(n_records[status == "active"]) / sum(n_records),
      1
    ),
    pct_incl_defunct = round(
      100 * sum(n_records[status != "absent"]) / sum(n_records),
      1
    )
  )
}
df_coverage <-
  dplyr::bind_rows(
    df_by_code |>
      dplyr::group_by(digits = as.character(digits)) |>
      summarise_coverage(),
    df_by_code |> summarise_coverage() |> dplyr::mutate(digits = "all")
  )

df_source <- tibble::tibble(
  marc_from = min(df_marc$file),
  marc_to = max(df_marc$file),
  marc_commit = marc_commit,
  # JST regardless of TZ: r-lib/actions/setup-r sets TZ=UTC on GitHub Actions
  generated_on = format(Sys.time(), "%Y-%m-%d", tz = "Asia/Tokyo"),
  table_version = pins::pin_meta(
    pins::board_folder(here::here("data-raw")),
    "isbn-group4-publisher"
  )$local$version
)
df_by_code <- dplyr::cross_join(df_by_code, df_source)
df_coverage <- dplyr::cross_join(df_coverage, df_source)

utils::write.csv(
  df_by_code,
  file.path(out_dir, "by_code.csv"),
  row.names = FALSE,
  fileEncoding = "UTF-8"
)
utils::write.csv(
  df_coverage,
  file.path(out_dir, "coverage.csv"),
  row.names = FALSE,
  fileEncoding = "UTF-8"
)

cat(
  "MARC parts:",
  length(parts),
  sprintf("(%s to %s)", min(df_marc$file), max(df_marc$file)),
  "\nrecords:",
  nrow(df_marc),
  "/ with a 978-4 ISBN:",
  dplyr::n_distinct(df_record_code$rec_id),
  "\n"
)
print(df_coverage, n = Inf)
