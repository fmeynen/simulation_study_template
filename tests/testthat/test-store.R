box::use(R/store, R/scenarios)

key_settings <- function() {
  list(
    name = "toy_two_arm",
    grid = scenarios$build_grid(n = c(5, 8), effect = c(0, 0.5), distribution = "normal"),
    B = 3L,
    seed_base = 1L,
    methods = c("welch_t", "wilcoxon"),
    method_settings = list(),
    alpha = 0.05
  )
}

key_versions <- function() {
  list(welch_t = 1L, wilcoxon = 1L, generator = 1L, data_schema_version = 1L)
}

# A tiny run record, built by hand (no pipeline run).
run_inputs <- function(name = "store_test", smoke = NULL) {
  settings <- list(
    name = name,
    grid = scenarios$build_grid(n = 5, effect = c(0, 1), distribution = "normal"),
    B = 2L,
    seed_base = 7L,
    methods = "welch_t",
    method_settings = list(welch_t = list()),
    alpha = 0.05,
    smoke = smoke
  )
  settings <- settings[!vapply(settings, is.null, logical(1L))]
  list(
    settings = settings,
    versions = list(welch_t = 1L, generator = 1L),
    units = data.frame(
      scenario_id = 1:2, method = "welch_t", method_version = 1L, status = "success",
      n_replicates = 2L, n_failures = 0L, time_seconds = c(0.01, 0.02)
    ),
    results = data.frame(
      scenario_id = c(1L, 1L, 2L, 2L), replicate = c(1L, 2L, 1L, 2L), estimate = c(0.1, -0.2, 1.1, 0.9)
    ),
    aggregation = data.frame(scenario_id = 1:2, method = "welch_t", n_replicates = 2L, bias = c(-0.05, 0))
  )
}

save_inputs <- function(inputs) {
  store$save_run(inputs$settings, inputs$versions, inputs$units, inputs$results, inputs$aggregation)
}

# Run key ------------------------------------------------------------------------------------

test_that("the run key is pinned for a fixed input", {
  # This literal guards key stability across R and package versions (digest, serialisation).
  # Never regenerate it to make this test pass: a changed key orphans every stored run.
  expect_identical(store$run_key(key_settings(), key_versions()), "d1bcb35b8c7aa1e7")
})

test_that("the run key does not depend on the order of settings, top level or nested", {
  settings <- key_settings()
  settings$method_settings <- list(welch_t = list(a = 1, b = "x"), wilcoxon = list(exact = TRUE))
  reordered <- rev(settings)
  reordered$method_settings <- list(wilcoxon = list(exact = TRUE), welch_t = list(b = "x", a = 1))

  expect_identical(store$run_key(reordered, rev(key_versions())), store$run_key(settings, key_versions()))
})

test_that("the run key ignores parallel and n_cores", {
  key <- store$run_key(key_settings(), key_versions())

  expect_identical(store$run_key(c(key_settings(), list(parallel = TRUE, n_cores = 4L)), key_versions()), key)
  expect_identical(store$run_key(c(key_settings(), list(parallel = FALSE, n_cores = 1L)), key_versions()), key)
})

test_that("the run key is the same for B = 3L and B = 3, and for other grid row names", {
  key <- store$run_key(key_settings(), key_versions())
  settings <- key_settings()
  settings$B <- 3
  expect_identical(store$run_key(settings, key_versions()), key)

  settings <- key_settings()
  rownames(settings$grid) <- c("11", "12", "13", "14")
  expect_identical(store$run_key(settings, key_versions()), key)
})

test_that("the run key changes with B, the grid, a method version and a schema version", {
  key <- store$run_key(key_settings(), key_versions())

  settings <- key_settings()
  settings$B <- 4L
  expect_false(store$run_key(settings, key_versions()) == key)

  settings <- key_settings()
  settings$grid$effect[2L] <- 0.25
  expect_false(store$run_key(settings, key_versions()) == key)

  versions <- key_versions()
  versions$welch_t <- 2L
  expect_false(store$run_key(key_settings(), versions) == key)

  versions <- key_versions()
  versions$data_schema_version <- 2L
  expect_false(store$run_key(key_settings(), versions) == key)
})

# Results root -------------------------------------------------------------------------------

test_that("results_root() is SIM_RESULTS_ROOT when set, otherwise results/ in the repo root", {
  withr::local_envvar(SIM_RESULTS_ROOT = "")
  expect_identical(store$results_root(), file.path(repo_root, "results"))

  withr::local_envvar(SIM_RESULTS_ROOT = "some/where")
  expect_identical(store$results_root(), "some/where")
})

# save_run() and load_run() ------------------------------------------------------------------

test_that("save_run() writes the run folder and summary and load_run() reads them back", {
  root <- local_results_root()
  inputs <- run_inputs()
  run <- save_inputs(inputs)
  key <- store$run_key(inputs$settings, inputs$versions)

  expect_identical(run$experiment, "store_test")
  expect_identical(run$run_key, key)
  expect_identical(run$run_dir, file.path(root, "runs", "store_test", key))
  expect_setequal(list.files(run$run_dir), c("manifest.rds", "combined.rds", "aggregation.rds"))
  expect_identical(run$summary_csv, file.path(root, "summaries", "store_test", paste0(key, ".csv")))
  expect_identical(run$summary_json, file.path(root, "summaries", "store_test", paste0(key, ".json")))
  expect_true(all(file.exists(c(run$summary_csv, run$summary_json))))

  loaded <- store$load_run("store_test", key)
  manifest <- loaded$manifest
  expect_named(
    manifest,
    c("run_key", "experiment", "smoke", "settings", "versions", "units", "created_at", "git_commit")
  )
  expect_identical(manifest$run_key, key)
  expect_identical(manifest$experiment, "store_test")
  expect_false(manifest$smoke)
  expect_identical(manifest$settings, inputs$settings)
  expect_identical(manifest$versions, inputs$versions)
  expect_identical(manifest$units, inputs$units)
  expect_match(manifest$created_at, "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}[+-]\\d{2}:\\d{2}$")
  expect_type(manifest$git_commit, "character")
  expect_identical(loaded$combined, list(results = inputs$results, grid = inputs$settings$grid))
  expect_identical(loaded$aggregation, inputs$aggregation)
})

test_that("the summary CSV holds the aggregation rows and the JSON the run key", {
  local_results_root()
  inputs <- run_inputs()
  run <- save_inputs(inputs)

  csv <- utils::read.csv(run$summary_csv)
  expect_identical(nrow(csv), nrow(inputs$aggregation))
  expect_identical(names(csv), names(inputs$aggregation))
  expect_identical(csv$scenario_id, inputs$aggregation$scenario_id)
  expect_identical(csv$bias, inputs$aggregation$bias)

  json <- jsonlite::fromJSON(run$summary_json)
  expect_identical(json$run_key, run$run_key)
  expect_identical(json$experiment, "store_test")
  expect_false(json$smoke)
  expect_identical(nrow(json$settings$grid), nrow(inputs$settings$grid))
  expect_identical(json$versions$welch_t, 1L)
  expect_true(all(c("created_at", "git_commit") %in% names(json)))
})

test_that("smoke runs get the _smoke suffix; smoke, full and other experiments never share a place", {
  local_results_root()
  full <- save_inputs(run_inputs())
  smoke <- save_inputs(run_inputs(smoke = TRUE))
  other <- save_inputs(run_inputs(name = "other-test"))

  expect_true(store$load_run("store_test", smoke$run_key)$manifest$smoke)
  expect_match(basename(smoke$summary_csv), "^[0-9a-f]{16}_smoke\\.csv$")
  expect_match(basename(smoke$summary_json), "^[0-9a-f]{16}_smoke\\.json$")
  expect_match(basename(full$summary_csv), "^[0-9a-f]{16}\\.csv$")

  places <- unlist(lapply(list(full, smoke, other), `[`, c("run_dir", "summary_csv", "summary_json")))
  expect_identical(anyDuplicated(places), 0L)
})

test_that("saving the same run twice overwrites its files and leaves no temporary files", {
  local_results_root()
  inputs <- run_inputs()
  first <- save_inputs(inputs)
  inputs$aggregation$bias <- c(1, 2)
  second <- save_inputs(inputs)

  expect_identical(second$run_key, first$run_key)
  expect_identical(store$load_run("store_test", first$run_key)$aggregation$bias, c(1, 2))
  expect_equal(utils::read.csv(second$summary_csv)$bias, c(1, 2))
  expect_setequal(list.files(second$run_dir), c("manifest.rds", "combined.rds", "aggregation.rds"))
  expect_setequal(list.files(dirname(second$summary_csv)), basename(c(second$summary_csv, second$summary_json)))
})

test_that("load_run() stops for an unknown run, naming it, the folder and how to make it", {
  root <- local_results_root()
  folder <- file.path(root, "runs", "store_test", "0123456789abcdef")

  expect_error(
    store$load_run("store_test", "0123456789abcdef"),
    "'0123456789abcdef'.*'store_test'.*experiments/store_test\\.R first"
  )
  expect_error(store$load_run("store_test", "0123456789abcdef"), folder, fixed = TRUE)
})

test_that("load_summary() reads the summary of a full or a smoke run back as the aggregation table", {
  local_results_root()
  full <- run_inputs()
  smoke <- run_inputs(smoke = TRUE)
  smoke$aggregation$bias <- c(1, 2)
  full_run <- save_inputs(full)
  smoke_run <- save_inputs(smoke)

  expect_equal(store$load_summary("store_test", full_run$run_key, smoke = FALSE), full$aggregation)
  expect_equal(store$load_summary("store_test", smoke_run$run_key, smoke = TRUE), smoke$aggregation)
})

test_that("load_summary() keeps string columns as strings and reads NA back as NA", {
  local_results_root()
  inputs <- run_inputs()
  inputs$aggregation$distribution <- c("normal", "lognormal")
  inputs$aggregation$power <- c(NA, 0.5)
  run <- save_inputs(inputs)

  summary <- store$load_summary("store_test", run$run_key, smoke = FALSE)
  expect_type(summary$method, "character")
  expect_identical(summary$distribution, c("normal", "lognormal"))
  expect_identical(summary$power, c(NA, 0.5))
})

test_that("load_summary() reads a column that is NA throughout back as double, not logical", {
  local_results_root()
  inputs <- run_inputs()
  inputs$aggregation$power <- NA_real_
  run <- save_inputs(inputs)

  expect_identical(store$load_summary("store_test", run$run_key, smoke = FALSE)$power, c(NA_real_, NA_real_))
})

test_that("load_summary() stops for a missing summary, naming it, the file and how to make it", {
  root <- local_results_root()
  run <- save_inputs(run_inputs())
  file <- file.path(root, "summaries", "store_test", paste0(run$run_key, "_smoke.csv"))

  expect_error(
    store$load_summary("store_test", run$run_key, smoke = TRUE),
    paste0("'", run$run_key, "'.*'store_test'.*experiments/store_test\\.R first")
  )
  expect_error(store$load_summary("store_test", run$run_key, smoke = TRUE), file, fixed = TRUE)
  expect_error(store$load_summary("store_test", "0123456789abcdef", smoke = FALSE), "first")
})

test_that("an unsafe experiment name or run key stops", {
  local_results_root()

  expect_error(save_inputs(run_inputs(name = "../escape")), "experiment name")
  expect_error(store$load_run("a b", "0123456789abcdef"), "experiment name")
  expect_error(store$load_summary("a b", "0123456789abcdef", smoke = FALSE), "experiment name")
  expect_error(store$load_summary("store_test", "../x", smoke = FALSE), "run key")
  expect_error(store$load_summary("store_test", "0123456789abcdef", smoke = NA), "smoke")
})

# Git ignores --------------------------------------------------------------------------------

test_that("run folders and smoke summaries are git-ignored, full summaries are not", {
  git <- Sys.which("git")
  skip_if(!nzchar(git), "git is not available")
  ignored <- function(path) {
    suppressWarnings(system2(git, c("-C", shQuote(repo_root), "check-ignore", "-q", path))) == 0L
  }
  key <- "0123456789abcdef"

  expect_true(ignored(paste0("results/runs/toy_two_arm/", key, "/manifest.rds")))
  expect_true(ignored(paste0("results/summaries/toy_two_arm/", key, "_smoke.csv")))
  expect_false(ignored(paste0("results/summaries/toy_two_arm/", key, ".csv")))
})
