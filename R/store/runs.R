# Saving and loading a run: the run folder (manifest, combined, aggregation) and the summary.

box::use(
  ./key[run_key],
  ./paths[check_experiment, check_run_key, repo_root, run_dir, summary_path],
  ./write[write_csv, write_json, write_rds],
)

git_commit <- function() {
  commit <- tryCatch(
    suppressWarnings(system2("git", c("-C", shQuote(repo_root), "rev-parse", "HEAD"), stdout = TRUE, stderr = FALSE)),
    error = function(e) NA_character_
  )
  if (length(commit) != 1L || !is.null(attr(commit, "status")) || !grepl("^[0-9a-f]{40}$", commit)) {
    return(NA_character_)
  }
  commit
}

# ISO 8601 with the offset written as +hh:mm.
now_iso <- function() {
  sub("([+-][0-9]{2})([0-9]{2})$", "\\1:\\2", format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"))
}

save_run <- function(settings, versions, units, results, aggregation) {
  experiment <- check_experiment(settings$name)
  smoke <- isTRUE(settings$smoke)
  key <- run_key(settings, versions)
  created_at <- now_iso()
  commit <- git_commit()

  dir <- run_dir(experiment, key)
  manifest <- list(
    run_key = key, experiment = experiment, smoke = smoke, settings = settings, versions = versions,
    units = units, created_at = created_at, git_commit = commit
  )
  write_rds(manifest, file.path(dir, "manifest.rds"))
  write_rds(list(results = results, grid = settings$grid), file.path(dir, "combined.rds"))
  write_rds(aggregation, file.path(dir, "aggregation.rds"))

  csv <- summary_path(experiment, key, smoke, "csv")
  json <- summary_path(experiment, key, smoke, "json")
  write_csv(aggregation, csv)
  write_json(
    list(
      experiment = experiment, run_key = key, smoke = smoke, settings = settings, versions = versions,
      created_at = created_at, git_commit = commit
    ),
    json
  )

  list(experiment = experiment, run_key = key, run_dir = dir, summary_csv = csv, summary_json = json)
}

load_run <- function(experiment, run_key) {
  check_experiment(experiment)
  check_run_key(run_key)
  dir <- run_dir(experiment, run_key)
  files <- file.path(dir, c("manifest.rds", "combined.rds", "aggregation.rds"))
  if (!all(file.exists(files))) {
    stop(
      "No run '", run_key, "' of experiment '", experiment, "': looked in '", dir, "'. ",
      "Run experiments/", experiment, ".R first.",
      call. = FALSE
    )
  }
  list(manifest = readRDS(files[[1L]]), combined = readRDS(files[[2L]]), aggregation = readRDS(files[[3L]]))
}

load_summary <- function(experiment, run_key, smoke) {
  check_experiment(experiment)
  check_run_key(run_key)
  if (!(isTRUE(smoke) || isFALSE(smoke))) {
    stop("'smoke' must be TRUE or FALSE; got ", paste(deparse(smoke), collapse = " "), ".", call. = FALSE)
  }
  file <- summary_path(experiment, run_key, smoke, "csv")
  if (!file.exists(file)) {
    stop(
      "No ", if (smoke) "smoke " else "", "summary of run '", run_key, "' of experiment '", experiment,
      "': looked for '", file, "'. Run experiments/", experiment, ".R first",
      if (smoke) " (with settings(smoke = TRUE))" else "", ".",
      call. = FALSE
    )
  }
  summary <- utils::read.csv(file, stringsAsFactors = FALSE, na.strings = "NA", fileEncoding = "UTF-8")
  # The CSV holds no types: a column that is NA throughout (power when every effect is 0) would
  # come back logical. Every such column of an aggregation table is a metric, so make it double.
  all_na <- vapply(summary, function(column) is.logical(column) && all(is.na(column)), logical(1L))
  summary[all_na] <- lapply(summary[all_na], as.double)
  summary
}
