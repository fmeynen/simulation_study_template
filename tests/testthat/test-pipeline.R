box::use(R/pipeline, R/scenarios, R/methods, R/store)

toy_settings <- function(grid = scenarios$build_grid(n = c(5, 8), effect = c(0, 1), distribution = "normal"),
                         B = 3L, seed_base = 123L) {
  list(
    name = "pipeline_test",
    grid = grid,
    B = B,
    seed_base = seed_base,
    methods = "welch_t",
    method_settings = list(),
    alpha = 0.05
  )
}

# Runs quietly, saving to a fresh temporary results root that lasts for the calling test.
run_quietly <- function(settings, env = parent.frame()) {
  local_results_root(env)
  suppressMessages(pipeline$run_experiment(settings))
}

# The columns that depend on the draws (not on timing).
draw_columns <- c("scenario_id", "replicate", "method", "estimate", "se", "df", "p_value")

test_that("run_experiment() returns the result rows and the aggregation table", {
  run <- run_quietly(toy_settings(B = 3L))

  expect_identical(names(run$results), names(methods$result_columns))
  expect_identical(nrow(run$results), 4L * 3L)
  expect_identical(run$aggregation$scenario_id, 1:4)
  expect_identical(run$aggregation$n_replicates, rep(3L, 4L))
})

test_that("the draws of replicate b of a scenario are the same whether B is 3 or 10", {
  small <- run_quietly(toy_settings(B = 3L))$results
  large <- run_quietly(toy_settings(B = 10L))$results

  large <- large[large$replicate <= 3L, draw_columns]
  rownames(large) <- NULL
  expect_identical(large, small[, draw_columns])
})

test_that("the draws of a scenario do not depend on the order in which scenarios are processed", {
  grid <- toy_settings()$grid
  forward <- run_quietly(toy_settings(grid = grid))$results
  backward <- run_quietly(toy_settings(grid = grid[rev(seq_len(nrow(grid))), ]))$results

  backward <- backward[order(backward$scenario_id, backward$replicate), draw_columns]
  rownames(backward) <- NULL
  expect_identical(backward, forward[, draw_columns])
})

test_that("streams follow scenario_id: scenarios with the same values get different draws", {
  one <- scenarios$build_grid(n = 5, effect = 0, distribution = "normal")
  results <- run_quietly(toy_settings(grid = scenarios$bind_grids(one, one)))$results

  expect_false(any(results$estimate[results$scenario_id == 1L] == results$estimate[results$scenario_id == 2L]))
})

test_that("the draws change with seed_base", {
  first <- run_quietly(toy_settings(seed_base = 1L))$results
  second <- run_quietly(toy_settings(seed_base = 2L))$results

  expect_false(any(first$estimate == second$estimate))
})

test_that("run_experiment() leaves the caller's RNG state unchanged", {
  withr::local_seed(5L)
  before <- .Random.seed

  run_quietly(toy_settings())

  expect_identical(.Random.seed, before)
})

test_that("run_experiment() reports progress and ends with the aggregation table", {
  local_results_root()
  expect_message(pipeline$run_experiment(toy_settings()), "type_i_error")
})

test_that("run_experiment() stops on missing or unknown settings and unregistered methods", {
  settings <- toy_settings()

  expect_error(run_quietly(settings[setdiff(names(settings), "seed_base")]), "Missing setting.*'seed_base'")
  expect_error(run_quietly(c(settings, list(n_core = 2L))), "Unknown setting.*'n_core'")

  settings$methods <- c("welch_t", "welch")
  expect_error(run_quietly(settings), "'welch'")

  settings <- toy_settings()
  settings$method_settings <- list(wilcox = list())
  expect_error(run_quietly(settings), "method_settings.*'wilcox'")
})

test_that("run_experiment() stops on a smoke setting that is not TRUE or FALSE", {
  for (smoke in list(NA, "yes", c(TRUE, FALSE), 1)) {
    expect_error(run_quietly(c(toy_settings(), list(smoke = smoke))), "'smoke' must be TRUE or FALSE")
  }
})

# Saving the run ----------------------------------------------------------------------------

test_that("the handle points at the run folder and the summary under the results root", {
  root <- local_results_root()
  run <- suppressMessages(pipeline$run_experiment(toy_settings()))

  expect_named(run, c("experiment", "run_key", "run_dir", "summary_csv", "summary_json", "results", "aggregation"))
  expect_identical(run$experiment, "pipeline_test")
  expect_match(run$run_key, "^[0-9a-f]{16}$")
  expect_identical(run$run_dir, file.path(root, "runs", "pipeline_test", run$run_key))
  expect_true(dir.exists(run$run_dir))
  expect_true(file.exists(run$summary_csv))
  expect_true(file.exists(run$summary_json))
  expect_identical(run$summary_csv, file.path(root, "summaries", "pipeline_test", paste0(run$run_key, ".csv")))
})

test_that("the progress messages name the run key and the run folder", {
  local_results_root()
  messages <- character()
  run <- withCallingHandlers(
    pipeline$run_experiment(toy_settings()),
    message = function(m) {
      messages <<- c(messages, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )

  last <- messages[[length(messages)]]
  expect_match(last, run$run_key, fixed = TRUE)
  expect_match(last, run$run_dir, fixed = TRUE)
})

test_that("store$load_run() gives back the results, the aggregation and a manifest with the units", {
  settings <- toy_settings()
  settings$methods <- c("welch_t", "wilcoxon")
  run <- run_quietly(settings)

  loaded <- store$load_run(run$experiment, run$run_key)
  expect_identical(loaded$combined$results, run$results)
  expect_identical(loaded$combined$grid, settings$grid)
  expect_identical(loaded$aggregation, run$aggregation)

  units <- loaded$manifest$units
  expect_named(
    units, c("scenario_id", "method", "method_version", "status", "n_replicates", "n_failures", "time_seconds")
  )
  expect_identical(nrow(units), 4L * 2L)
  expect_identical(unique(units[c("scenario_id", "method")]), units[c("scenario_id", "method")])
  expect_setequal(paste(units$scenario_id, units$method), paste(rep(1:4, each = 2L), c("welch_t", "wilcoxon")))
  expect_identical(units$status, rep("success", 8L))
  expect_identical(units$n_replicates, rep(3L, 8L))
  expect_identical(units$n_failures, rep(0L, 8L))
  expect_true(all(units$time_seconds >= 0))
})

test_that("the versions in the manifest hold the requested methods' versions only", {
  settings <- toy_settings()
  settings$methods <- c("wilcoxon", "welch_t")
  run <- run_quietly(settings)

  versions <- store$load_run(run$experiment, run$run_key)$manifest$versions
  expect_named(
    versions,
    c("methods", "generator", "data_schema", "results_schema", "convergence_status", "aggregation", "rng_scheme")
  )
  specs <- methods$registry()
  expect_identical(versions$methods, list(wilcoxon = specs$wilcoxon$version, welch_t = specs$welch_t$version))
  expect_identical(versions$rng_scheme, pipeline$rng_scheme_version)
  expect_identical(store$run_key(settings, versions), run$run_key)
})

test_that("smoke and full settings give different run keys, and only smoke summaries get _smoke", {
  full <- run_quietly(c(toy_settings(), list(smoke = FALSE)))
  smoke <- run_quietly(c(toy_settings(), list(smoke = TRUE)))

  expect_false(identical(full$run_key, smoke$run_key))
  expect_identical(basename(smoke$summary_csv), paste0(smoke$run_key, "_smoke.csv"))
  expect_identical(basename(smoke$summary_json), paste0(smoke$run_key, "_smoke.json"))
  expect_identical(basename(full$summary_csv), paste0(full$run_key, ".csv"))
  expect_identical(store$load_run(smoke$experiment, smoke$run_key)$manifest$smoke, TRUE)
})

test_that("run_versions() gives the versions the pipeline put in the manifest and the run key", {
  settings <- toy_settings()
  run <- run_quietly(settings)

  versions <- pipeline$run_versions(settings)
  expect_identical(versions, store$load_run(run$experiment, run$run_key)$manifest$versions)
  expect_identical(store$run_key(settings, versions), run$run_key)
})

test_that("run_versions() stops on a method that is not registered, naming it", {
  settings <- toy_settings()
  settings$methods <- c("welch_t", "no_such_method")

  expect_error(pipeline$run_versions(settings), "'no_such_method'")
})
