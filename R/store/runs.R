# Saving and loading a run: the run folder (manifest, combined, aggregation) and the summary.

box::use(
  ./key[run_key],
  ./meta[git_commit, now_iso],
  ./paths[check_experiment, check_run_key, run_dir, summary_path],
  ./write[check_writable, write_csv, write_json, write_rds],
)

save_run <- function(settings, versions, units, results, aggregation) {
  check_writable()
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
  # The CSV holds no types: a column that is NA throughout would come back logical. Summaries
  # hold numbers there (power when every effect is 0), so read it as double, as documented.
  all_na <- vapply(summary, function(column) is.logical(column) && all(is.na(column)), logical(1L))
  summary[all_na] <- lapply(summary[all_na], as.double)
  summary
}
