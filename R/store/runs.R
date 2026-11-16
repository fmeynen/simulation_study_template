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
