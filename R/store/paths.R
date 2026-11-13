# Where stored files live: the results root, the repo root and the folder names.

# The repo root, found from this module's own location (R/store/), not from the working directory.
repo_root <- normalizePath(box::file("..", ".."), winslash = "/")

results_root <- function() {
  root <- Sys.getenv("SIM_RESULTS_ROOT")
  if (nzchar(root)) root else file.path(repo_root, "results")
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
