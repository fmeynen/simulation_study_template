# Parallel running: parallel = serial, only the main process writes, default_n_cores().
# Each parallel run starts a PSOCK cluster, which takes a few seconds. The write guard itself is
# tested in test-store.R; the pipeline checks that every worker has it when the cluster starts.

box::use(R/pipeline, R/scenarios, R/store)

parallel_settings <- function(parallel = FALSE, n_cores = 2L) {
  list(
    name = "parallel_test",
    grid = scenarios$bind_grids(study_grid(), study_grid()), # 8 scenarios: study_grid() twice
    B = 3L,
    seed_base = 808L,
    methods = study_methods,
    method_settings = list(),
    alpha = 0.05,
    parallel = parallel,
    n_cores = n_cores
  )
}

# Runs quietly in the current results root: list(run, units).
run_in_root <- function(settings) {
  run <- suppressMessages(pipeline$run_experiment(settings))
  list(run = run, units = store$load_run(run$experiment, run$run_key)$manifest$units)
}

untimed <- function(x) {
  x$time_seconds <- NULL
  x
}

index_rows <- function(root) {
  con <- DBI::dbConnect(RSQLite::SQLite(), file.path(root, "index.sqlite"))
  on.exit(DBI::dbDisconnect(con))
  DBI::dbReadTable(con, "files")
}

test_that("default_n_cores() is the number of physical cores minus one, at least 1", {
  n <- pipeline$default_n_cores()
  physical <- parallel::detectCores(logical = FALSE)

  expect_type(n, "integer")
  expect_length(n, 1L)
  expect_gte(n, 1L)
  if (!is.na(physical)) expect_identical(n, max(1L, as.integer(physical) - 1L))
})

test_that("run_experiment() stops on parallel or n_cores of the wrong type", {
  settings <- parallel_settings()
  expect_error(pipeline$run_experiment(utils::modifyList(settings, list(parallel = "yes"))), "parallel")
  expect_error(pipeline$run_experiment(utils::modifyList(settings, list(n_cores = 0L))), "n_cores")
  expect_error(pipeline$run_experiment(utils::modifyList(settings, list(n_cores = 1.5))), "n_cores")
})

test_that("parallel and serial runs give identical results and units, also on a rerun that reuses units", {
  local_results_root()
  serial <- run_in_root(parallel_settings(parallel = FALSE))
  serial_rerun <- run_in_root(parallel_settings(parallel = FALSE))
  local_results_root()
  parallel <- run_in_root(parallel_settings(parallel = TRUE))
  parallel_rerun <- run_in_root(parallel_settings(parallel = TRUE))

  expect_identical(untimed(parallel$run$results), untimed(serial$run$results))
  expect_identical(untimed(parallel$units), untimed(serial$units))
  untimed_aggregation <- function(run) run$aggregation[setdiff(names(run$aggregation), "mean_time_seconds")]
  expect_identical(untimed_aggregation(parallel$run), untimed_aggregation(serial$run))
  expect_identical(parallel$run$run_key, serial$run$run_key)

  expect_true(all(parallel_rerun$units$status == "skipped_existing"))
  expect_identical(untimed(parallel_rerun$run$results), untimed(serial_rerun$run$results))
  expect_identical(untimed(parallel_rerun$units), untimed(serial_rerun$units))
  expect_identical(parallel_rerun$run$results, parallel$run$results)
})

test_that("a parallel run resumes the units a serial run stored, and vice versa", {
  local_results_root()
  settings <- parallel_settings(parallel = FALSE)
  settings$grid <- settings$grid[1:4, ]
  first <- run_in_root(settings)
  all_settings <- parallel_settings(parallel = TRUE)
  second <- run_in_root(all_settings)

  expect_identical(second$units$status, rep(c("skipped_existing", "success"), each = 4L * length(study_methods)))
  expect_identical(second$run$results[seq_len(nrow(first$run$results)), ], first$run$results)
})

test_that("after a parallel run the index has exactly one row per stored file", {
  root <- local_results_root()
  settings <- parallel_settings(parallel = TRUE)
  run_in_root(settings)
  rows <- index_rows(root)
  n_scenarios <- nrow(settings$grid)

  expect_identical(nrow(rows), n_scenarios + n_scenarios * length(settings$methods))
  expect_identical(sum(rows$kind == "generated"), n_scenarios)
  expect_identical(anyDuplicated(rows$path), 0L)
  expect_true(all(rows$time_seconds >= 0))
})

test_that("a parallel run leaves the main process able to write", {
  local_results_root()
  run_in_root(parallel_settings(parallel = TRUE))

  expect_identical(Sys.getenv("SIM_STORE_READ_ONLY"), "")
})

test_that("a parallel run leaves the caller's RNG state unchanged", {
  local_results_root()
  set.seed(42L)
  before <- .Random.seed
  run_in_root(parallel_settings(parallel = TRUE))

  expect_identical(.Random.seed, before)
})

test_that("the smoke run of the study experiment runs with parallel = TRUE", {
  local_results_root()
  env <- new.env()
  sys.source(file.path(repo_root, "experiments", paste0(study_experiment, ".R")), envir = env)
  settings <- env$settings(smoke = TRUE)
  settings$parallel <- TRUE
  settings$n_cores <- 2L
  parallel <- run_in_root(settings)
  settings$parallel <- FALSE
  serial <- run_in_root(settings)

  expect_identical(untimed(parallel$run$results), untimed(serial$run$results))
  expect_true(all(serial$units$status == "skipped_existing"))
})

test_that("a method whose fit() draws gives the same rows on a PSOCK worker as in this process", {
  drawing_spec <- list(
    name = "drawing",
    version = 1L,
    defaults = list(),
    fit = function(data, settings) list(estimate = stats::rnorm(1L))
  )
  environment(drawing_spec$fit) <- globalenv()
  data <- data.frame(scenario_id = 1L, replicate = rep(1:3, each = 2L), y = 0)
  states <- lecuyer_states(11L, 3L)
  run_drawing <- function(spec, data, states) {
    box::use(R/methods)
    rows <- methods$run_method(spec, data, list(), 0.05, rng_states = states)
    rows$time_seconds <- NULL
    rows
  }
  environment(run_drawing) <- globalenv()

  cluster <- parallel::makePSOCKcluster(1L, rscript_args = "--no-init-file")
  on.exit(parallel::stopCluster(cluster), add = TRUE)
  parallel::clusterCall(cluster, function(lib_paths, box_path) {
    .libPaths(lib_paths)
    options(box.path = box_path)
  }, .libPaths(), getOption("box.path"))
  on_worker <- parallel::clusterCall(cluster, run_drawing, drawing_spec, data, states)[[1L]]

  expect_identical(on_worker, run_drawing(drawing_spec, data, states))
  expect_identical(on_worker$estimate, first_draws(states))
})
