# cached(): reuse a stored file when the index vouches for it, otherwise compute, write and index it.

box::use(
  ./index[lookup_file, record_file],
  ./key[hash_key],
  ./meta[git_commit, now_iso],
  ./paths[check_kind, check_source, stored_path, stored_relative_path],
  ./write[write_rds],
)

# Why a stored file cannot be reused, or NA when it can.
reuse_problem <- function(entry, path) {
  if (is.null(entry)) {
    "no index entry"
  } else if (!file.exists(path)) {
    "file missing"
  } else if (!identical(unname(tools::md5sum(path)), entry$md5)) {
    "md5 mismatch"
  } else {
    NA_character_
  }
}

check_source_version <- function(source_version) {
  whole <- is.numeric(source_version) && length(source_version) == 1L && is.finite(source_version) &&
    source_version == round(source_version)
  if (!whole) stop("The source version must be one whole number.", call. = FALSE)
  invisible(source_version)
}

cached <- function(kind, key, compute, source, source_version, schema_versions = list()) {
  check_kind(kind)
  check_source(source)
  check_source_version(source_version)
  hash <- hash_key(key)
  relative <- stored_relative_path(kind, source, hash)
  path <- stored_path(kind, relative)

  reason <- reuse_problem(lookup_file(relative), path)
  if (is.na(reason)) {
    return(list(
      value = readRDS(path), key = hash, path = path, relative_path = relative, status = "skipped_existing",
      reason = reason
    ))
  }

  message("store: computing ", kind, " ", relative, " (", reason, ")")
  start <- proc.time()[["elapsed"]]
  value <- compute()
  elapsed <- proc.time()[["elapsed"]] - start
  write_rds(value, path)
  record_file(list(
    path = relative,
    kind = kind,
    key = hash,
    md5 = unname(tools::md5sum(path)),
    source = source,
    source_version = as.integer(source_version),
    schema_versions = as.character(jsonlite::toJSON(schema_versions, auto_unbox = TRUE, digits = NA)),
    created_at = now_iso(),
    git_commit = git_commit(),
    time_seconds = elapsed
  ))
  list(value = value, key = hash, path = path, relative_path = relative, status = "computed", reason = reason)
}
