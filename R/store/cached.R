# lookup() and cached(): reuse a stored file when the index vouches for it, otherwise compute,
# write and index it.

box::use(
  ./index[lookup_file, record_file],
  ./key[hash_key],
  ./meta[git_commit, now_iso],
  ./paths[check_kind, check_source, stored_path, stored_relative_path],
  ./write[check_writable, write_rds],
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

lookup <- function(kind, key, source) {
  check_kind(kind)
  check_source(source)
  hash <- hash_key(key)
  relative <- stored_relative_path(kind, source, hash)
  path <- stored_path(kind, relative)
  list(key = hash, path = path, relative_path = relative, reason = reuse_problem(lookup_file(relative), path))
}

cached <- function(kind, key, compute, source, source_version, schema_versions = list(), time_seconds = NULL) {
  check_writable()
  check_source_version(source_version)
  found <- lookup(kind, key, source)
  stored <- found[c("key", "path", "relative_path")]
  if (is.na(found$reason)) {
    return(c(list(value = readRDS(found$path)), stored, list(status = "skipped_existing", reason = found$reason)))
  }

  message("store: computing ", kind, " ", found$relative_path, " (", found$reason, ")")
  start <- proc.time()[["elapsed"]]
  value <- compute()
  elapsed <- if (is.null(time_seconds)) proc.time()[["elapsed"]] - start else time_seconds
  write_rds(value, found$path)
  record_file(list(
    path = found$relative_path,
    kind = kind,
    key = found$key,
    md5 = unname(tools::md5sum(found$path)),
    source = source,
    source_version = as.integer(source_version),
    schema_versions = as.character(jsonlite::toJSON(schema_versions, auto_unbox = TRUE, digits = NA)),
    created_at = now_iso(),
    git_commit = git_commit(),
    time_seconds = elapsed
  ))
  c(list(value = value), stored, list(status = "computed", reason = found$reason))
}
