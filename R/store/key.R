# Keys: hash_key() is an xxhash64 of a canonicalised list; the run key hashes the settings and versions.

# Settings that do not change results or are represented by versions, so they are never keyed raw.
unkeyed_settings <- c("parallel", "n_cores", "method_settings")

# Rebuilds every vector from scratch (x * 1, x & TRUE, vapply()), so ALTREP forms such as
# compact sequences (1:3) serialise like ordinary vectors; serializeVersion 3 keeps them apart.
canonicalise <- function(x) {
  if (is.data.frame(x)) x <- as.list(x)
  if (is.factor(x)) x <- as.character(x)
  if (is.list(x)) {
    x <- x[!vapply(x, is.null, logical(1L))]
    keys <- names(x)
    out <- lapply(unname(x), canonicalise)
    if (!is.null(keys)) {
      keys <- enc2utf8(keys)
      ord <- order(keys, method = "radix")
      out <- out[ord]
      names(out) <- keys[ord]
    }
    return(out)
  }
  keys <- names(x)
  attributes(x) <- NULL
  out <- switch(typeof(x),
    logical = x & TRUE,
    integer = ,
    double = as.double(x) * 1 + 0, # + 0 turns -0 into 0
    character = vapply(x, enc2utf8, character(1L), USE.NAMES = FALSE),
    NULL = NULL,
    stop("A key cannot hold a value of type '", typeof(x), "'.", call. = FALSE)
  )
  if (!is.null(keys)) names(out) <- enc2utf8(keys)
  out
}

hash_key <- function(key) {
  digest::digest(canonicalise(key), algo = "xxhash64", serializeVersion = 3)
}

run_key <- function(settings, versions) {
  settings <- settings[setdiff(names(settings), unkeyed_settings)]
  hash_key(list(settings = settings, versions = versions))
}
