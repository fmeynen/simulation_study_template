# Parallel running: parallel = serial, only the main process writes, default_n_cores().
# Each parallel run starts a PSOCK cluster, which takes a few seconds. The write guard itself is
# tested in test-store.R; the pipeline checks that every worker has it when the cluster starts.

box::use(R/pipeline, R/scenarios, R/store)

parallel_settings <- function(parallel = FALSE, n_cores = 2L) {
  list(
    name = "parallel_test",
    grid = scenarios$build_grid(n = c(5, 8), effect = c(0, 1), distribution = c("normal", "lognormal")),
    B = 3L,
    seed_base = 808L,
    methods = c("welch_t", "wilcoxon", "iterative_fit"),
    method_settings = list(iterative_fit = list(max_iterations = 50L)),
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

  expect_identical(second$units$status, rep(c("skipped_existing", "success"), each = 12L))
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

test_that("the toy smoke experiment runs with parallel = TRUE", {
  local_results_root()
  env <- new.env()
  sys.source(file.path(repo_root, "experiments", "toy_two_arm.R"), envir = env)
  settings <- env$settings(smoke = TRUE)
  settings$parallel <- TRUE
  settings$n_cores <- 2L
  parallel <- run_in_root(settings)
  settings$parallel <- FALSE
  serial <- run_in_root(settings)

  expect_identical(untimed(parallel$run$results), untimed(serial$run$results))
  expect_true(all(serial$units$status == "skipped_existing"))
})
