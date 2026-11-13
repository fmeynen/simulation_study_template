box::use(R/pipeline, R/scenarios, R/methods)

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

run_quietly <- function(settings) {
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
