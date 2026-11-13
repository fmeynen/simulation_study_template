box::use(R/aggregate, R/scenarios)

# Scenario 1 has effect 0 (null), scenario 2 has effect 1.
toy_grid <- scenarios$build_grid(n = 10, effect = c(0, 1), distribution = "normal")

result_rows <- function(scenario_id, estimate, ci_lower, ci_upper, reject, status = "success", alpha = 0.05) {
  data.frame(
    scenario_id = as.integer(scenario_id),
    replicate = seq_along(estimate),
    method = "m",
    estimate = estimate,
    ci_lower = ci_lower,
    ci_upper = ci_upper,
    reject = reject,
    alpha = alpha,
    status = status
  )
}

hand_built <- rbind(
  result_rows(1L,
    estimate = c(0.1, -0.3, 0.2), ci_lower = c(-1, -0.5, -0.2), ci_upper = c(1, -0.1, 0.6),
    reject = c(TRUE, FALSE, FALSE)
  ),
  # The third row is a failure: its values must not count, whatever they are.
  result_rows(2L,
    estimate = c(1.5, 0.5, 100), ci_lower = c(1, 0, 99), ci_upper = c(2, 0.8, 101),
    reject = c(TRUE, TRUE, FALSE), status = c("success", "success", "failure")
  )
)

test_that("aggregate_results() gives one row per scenario x method with the scenario columns", {
  aggregation <- aggregate$aggregate_results(hand_built, toy_grid, alpha = 0.05)

  expect_identical(aggregation$scenario_id, 1:2)
  expect_identical(aggregation$method, c("m", "m"))
  expect_identical(aggregation$effect, c(0, 1))
  expect_identical(aggregation$n_replicates, c(3L, 3L))
})

test_that("aggregate_results() computes bias, MSE and coverage, leaving out failure rows", {
  aggregation <- aggregate$aggregate_results(hand_built, toy_grid, alpha = 0.05)

  expect_equal(aggregation$bias, c(0, 0))
  expect_equal(aggregation$mse, c(0.14 / 3, 0.25))
  expect_equal(aggregation$coverage, c(2 / 3, 1 / 2))
})

test_that("rejection rates are type I error when the effect is 0 and power when it is not", {
  aggregation <- aggregate$aggregate_results(hand_built, toy_grid, alpha = 0.05)

  expect_equal(aggregation$type_i_error, c(1 / 3, NA))
  expect_equal(aggregation$power, c(NA, 1))
})

test_that("rows without a value do not count towards that metric", {
  rows <- result_rows(1L,
    estimate = c(0.2, NA), ci_lower = c(-1, NA), ci_upper = c(1, NA),
    reject = c(NA, TRUE)
  )

  aggregation <- aggregate$aggregate_results(rows, toy_grid, alpha = 0.05)

  expect_equal(aggregation$bias, 0.2)
  expect_equal(aggregation$coverage, 1)
  expect_equal(aggregation$type_i_error, 1)
})

test_that("aggregate_results() stops on more than one alpha, or an alpha other than the argument", {
  mixed <- rbind(
    result_rows(1L, 0, -1, 1, TRUE, alpha = 0.05),
    result_rows(2L, 1, 0, 2, TRUE, alpha = 0.1)
  )
  expect_error(aggregate$aggregate_results(mixed, toy_grid, alpha = 0.05), "more than one alpha")

  expect_error(aggregate$aggregate_results(hand_built, toy_grid, alpha = 0.1), "alpha")
})

test_that("aggregate_results() stops when required columns are missing, naming them", {
  expect_error(
    aggregate$aggregate_results(hand_built[, setdiff(names(hand_built), c("reject", "status"))], toy_grid, 0.05),
    "'reject', 'status'"
  )
  expect_error(aggregate$aggregate_results(hand_built, toy_grid[, -3L], 0.05), "'effect'")
})
