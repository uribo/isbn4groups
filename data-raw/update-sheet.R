# Update the public Google Sheet with the published pin.
# Run data-raw/publisher.R first so that the pin reflects the latest table.
# This overwrites the public sheet and needs OAuth in a browser.

# gargle uses httpuv for the browser-based OAuth flow
library(httpuv)

board <-
  pins::board_folder(here::here("data-raw"))

# pin_read() guesses column types and drops the leading zeros of publisher
# codes ("00" -> 0), so read every column of the CSV as character.
df_publisher_long <-
  board |>
  pins::pin_download("isbn-group4-publisher") |>
  utils::read.csv(colClasses = "character", fileEncoding = "UTF-8") |>
  tibble::as_tibble() |>
  pointblank::col_vals_regex(columns = code, regex = "^[0-9]{2,7}$")

# Create
# googlesheets4::gs4_create(
#   "isbn-group4-publisher",
#   sheets = list(`出版者一覧` = df_publisher_long)
# )
# Update
googlesheets4::write_sheet(
  df_publisher_long,
  ss = googlesheets4::gs4_find("isbn-group4-publisher")$id,
  sheet = "出版者一覧"
)
