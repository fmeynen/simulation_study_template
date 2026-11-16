# The SQLite index: one row per stored file, keyed by its path (relative to the root of its kind).
# Each call opens and closes its own connection, so no lock is held between calls; writes run in a
# transaction, and a busy timeout makes a second R session wait for the lock instead of failing.

box::use(
  ./paths[index_path],
  ./write[check_writable],
)

busy_timeout_ms <- 10000L

create_table <- paste(
  "CREATE TABLE IF NOT EXISTS files (",
  "path TEXT PRIMARY KEY NOT NULL, kind TEXT NOT NULL, key TEXT NOT NULL, md5 TEXT NOT NULL,",
  "source TEXT NOT NULL, source_version INTEGER NOT NULL, schema_versions TEXT NOT NULL,",
  "created_at TEXT NOT NULL, git_commit TEXT, time_seconds REAL",
  ")"
)

with_index <- function(use) {
  path <- index_path()
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  con <- DBI::dbConnect(RSQLite::SQLite(), path)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  DBI::dbExecute(con, paste0("PRAGMA busy_timeout = ", busy_timeout_ms))
  DBI::dbExecute(con, create_table)
  use(con)
}

# The index row of a stored file as a one-row data frame, or NULL when there is none.
lookup_file <- function(path) {
  with_index(function(con) {
    row <- DBI::dbGetQuery(con, "SELECT * FROM files WHERE path = ?", params = list(path))
    if (nrow(row) == 0L) NULL else row
  })
}

# Every index row, sorted by path.
all_files <- function() {
  with_index(function(con) DBI::dbGetQuery(con, "SELECT * FROM files ORDER BY path"))
}

# Deletes the index rows of the given paths, in one transaction.
delete_files <- function(paths) {
  check_writable()
  with_index(function(con) {
    DBI::dbWithTransaction(con, {
      for (path in paths) DBI::dbExecute(con, "DELETE FROM files WHERE path = ?", params = list(path))
    })
  })
  invisible(paths)
}

# Inserts or replaces the index row of a stored file. row: a named list, one value per column.
record_file <- function(row) {
  check_writable()
  with_index(function(con) {
    DBI::dbWithTransaction(con, {
      DBI::dbExecute(
        con,
        paste0(
          "INSERT OR REPLACE INTO files (", paste(names(row), collapse = ", "), ") VALUES (",
          paste(rep("?", length(row)), collapse = ", "), ")"
        ),
        params = unname(row)
      )
    })
  })
  invisible(row)
}
