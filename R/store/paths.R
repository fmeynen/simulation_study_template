# Where stored files live: the results root, the repo root and the folder names.

# The repo root, found from this module's own location (R/store/), not from the working directory.
repo_root <- normalizePath(box::file("..", ".."), winslash = "/")

results_root <- function() {
  root <- Sys.getenv("SIM_RESULTS_ROOT")
  if (nzchar(root)) root else file.path(repo_root, "results")
}

data_root <- function() {
  root <- Sys.getenv("SIM_DATA_ROOT")
  if (nzchar(root)) root else file.path(repo_root, "data")
}

index_path <- function() {
  file.path(results_root(), "index.sqlite")
}

# Stored files: the root and the folder of each kind.
kinds <- list(
  generated = list(root = data_root, folder = "generated"),
  unit = list(root = results_root, folder = "units")
)

check_kind <- function(kind) {
  if (!is.character(kind) || length(kind) != 1L || !kind %in% names(kinds)) {
    stop(
      "The kind of a stored file must be one of ", paste0("'", names(kinds), "'", collapse = ", "), "; got ",
      paste(deparse(kind), collapse = " "), ".",
      call. = FALSE
    )
  }
  invisible(kind)
}

check_source <- function(source) {
  safe <- is.character(source) && length(source) == 1L && !is.na(source) && grepl("^[A-Za-z0-9_-]+$", source)
  if (!safe) {
    stop(
      "The source (generator or method name) must be one string of letters, digits, '_' and '-' ",
      "(it names a folder); got ", paste(deparse(source), collapse = " "), ".",
      call. = FALSE
    )
  }
  invisible(source)
}

# The path of a stored file relative to the root of its kind, as the index records it.
stored_relative_path <- function(kind, source, key) {
  paste(kinds[[kind]]$folder, source, paste0(key, ".rds"), sep = "/")
}

stored_path <- function(kind, relative_path) {
  file.path(kinds[[kind]]$root(), relative_path)
}

check_experiment <- function(experiment) {
  safe <- is.character(experiment) && length(experiment) == 1L && !is.na(experiment) &&
    grepl("^[A-Za-z0-9_-]+$", experiment)
  if (!safe) {
    stop(
      "The experiment name must be one string of letters, digits, '_' and '-' (it names a folder); got ",
      paste(deparse(experiment), collapse = " "), ".",
      call. = FALSE
    )
  }
  invisible(experiment)
}

check_run_key <- function(run_key) {
  if (!is.character(run_key) || length(run_key) != 1L || is.na(run_key) || !grepl("^[0-9a-f]{16}$", run_key)) {
    stop(
      "The run key must be one string of 16 hex characters (from run_key()); got ",
      paste(deparse(run_key), collapse = " "), ".",
      call. = FALSE
    )
  }
  invisible(run_key)
}

run_dir <- function(experiment, run_key) {
  file.path(results_root(), "runs", experiment, run_key)
}

summary_path <- function(experiment, run_key, smoke, ext) {
  file.path(results_root(), "summaries", experiment, paste0(run_key, if (smoke) "_smoke", ".", ext))
}
