# Atomic writes: write to a temporary file in the target folder, then rename it to the target,
# so a crash never leaves a half-written file under the target name.

write_atomic <- function(path, write) {
  folder <- dirname(path)
  dir.create(folder, recursive = TRUE, showWarnings = FALSE)
  tmp <- tempfile(tmpdir = folder)
  on.exit(if (file.exists(tmp)) unlink(tmp), add = TRUE)
  write(tmp)
  if (!file.rename(tmp, path)) {
    # file.rename() replaces an existing target on Windows and Unix; this is a fallback.
    unlink(path)
    if (!file.rename(tmp, path)) {
      stop("Could not write '", path, "' (renaming the temporary file failed).", call. = FALSE)
    }
  }
  invisible(path)
}

write_rds <- function(object, path) {
  write_atomic(path, function(tmp) saveRDS(object, tmp))
}

write_csv <- function(data, path) {
  write_atomic(path, function(tmp) utils::write.csv(data, tmp, row.names = FALSE, fileEncoding = "UTF-8"))
}

write_json <- function(object, path) {
  json <- jsonlite::toJSON(
    object,
    pretty = TRUE, auto_unbox = TRUE, digits = NA, na = "null", null = "null", dataframe = "rows"
  )
  write_atomic(path, function(tmp) writeLines(enc2utf8(as.character(json)), tmp, useBytes = TRUE))
}
