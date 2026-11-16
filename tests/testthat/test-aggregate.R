box::use(R/aggregate, R/methods)

# A hand-built scenario grid: scenario 1 has effect 0 (null), scenario 2 has effect 1.
hand_grid <- data.frame(scenario_id = 1:2, n = 10L, effect = c(0, 1), distribution = "normal")

result_rows <- function(scenario_id, estimate, ci_lower, ci_upper, reject, status = "success", alpha = 0.05,
                        convergence_status = ifelse(status == "failure", "error", "converged_ok"),
                        time_seconds = 0.5) {
  data.frame(
    scenario_id = as.integer(scenario_id),
    replicate = seq_along(estimate),
    method = "m",
    estimate = estimate,
    ci_lower = ci_lower,
    ci_upper = ci_upper,
    reject = reject,
    alpha = alpha,
    status = status,
    convergence_status = convergence_status,
    time_seconds = time_seconds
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
  aggregation <- aggregate$aggregate_results(hand_built, hand_grid, alpha = 0.05)

  expect_identical(aggregation$scenario_id, 1:2)
  expect_identical(aggregation$method, c("m", "m"))
  expect_identical(aggregation$effect, c(0, 1))
  expect_identical(aggregation$n_replicates, c(3L, 3L))
})

test_that("aggregate_results() computes bias, MSE and coverage, leaving out failure rows", {
  aggregation <- aggregate$aggregate_results(hand_built, hand_grid, alpha = 0.05)

  expect_equal(aggregation$bias, c(0, 0))
  expect_equal(aggregation$mse, c(0.14 / 3, 0.25))
  expect_equal(aggregation$coverage, c(2 / 3, 1 / 2))
})

test_that("rejection rates are type I error when the effect is 0 and power when it is not", {
  aggregation <- aggregate$aggregate_results(hand_built, hand_grid, alpha = 0.05)

  expect_equal(aggregation$type_i_error, c(1 / 3, NA))
  expect_equal(aggregation$power, c(NA, 1))
})

test_that("rows without a value do not count towards that metric", {
  rows <- result_rows(1L,
    estimate = c(0.2, NA), ci_lower = c(-1, NA), ci_upper = c(1, NA),
    reject = c(NA, TRUE)
  )

  aggregation <- aggregate$aggregate_results(rows, hand_grid, alpha = 0.05)

  expect_equal(aggregation$bias, 0.2)
  expect_equal(aggregation$coverage, 1)
  expect_equal(aggregation$type_i_error, 1)
})

test_that("aggregate_results() stops on more than one alpha, or an alpha other than the argument", {
  mixed <- rbind(
    result_rows(1L, 0, -1, 1, TRUE, alpha = 0.05),
    result_rows(2L, 1, 0, 2, TRUE, alpha = 0.1)
  )
  expect_error(aggregate$aggregate_results(mixed, hand_grid, alpha = 0.05), "more than one alpha")

  expect_error(aggregate$aggregate_results(hand_built, hand_grid, alpha = 0.1), "alpha")
})

test_that("aggregate_results() stops when required columns are missing, naming them", {
  expect_error(
    aggregate$aggregate_results(hand_built[, setdiff(names(hand_built), c("reject", "status"))], hand_grid, 0.05),
    "'reject', 'status'"
  )
  expect_error(
    aggregate$aggregate_results(hand_built[, setdiff(names(hand_built), "convergence_status")], hand_grid, 0.05),
    "'convergence_status'"
  )
  expect_error(aggregate$aggregate_results(hand_built, hand_grid[, -3L], 0.05), "'effect'")
})

share_columns <- paste0("prop_", methods$convergence_statuses)

# Scenario 1, six rows: one of each convergence status. The skipped row has no values or time.
one_of_each <- result_rows(1L,
  estimate = c(NA, 0.2, 0.4, -0.2, 0, NA), ci_lower = c(NA, -1, -1, -1, -1, NA),
  ci_upper = c(NA, 1, 1, 1, 1, NA), reject = c(NA, TRUE, FALSE, FALSE, TRUE, NA),
  status = c("failure", rep("success", 4L), "skipped_by_config"),
  convergence_status = methods$convergence_statuses,
  time_seconds = c(0.1, 0.2, 0.3, 0.4, 0.5, NA)
)

test_that("convergence shares are per status and sum to 1 over every row", {
  aggregation <- aggregate$aggregate_results(one_of_each, hand_grid, alpha = 0.05)

  shares <- unlist(aggregation[1L, share_columns])
  expect_equal(unname(shares), rep(1 / 6, 6L))
  expect_equal(sum(shares), 1)

  aggregation <- aggregate$aggregate_results(hand_built, hand_grid, alpha = 0.05)
  expect_equal(aggregation$prop_error, c(0, 1 / 3))
  expect_equal(aggregation$prop_converged_ok, c(1, 2 / 3))
  expect_equal(rowSums(aggregation[, share_columns]), c(1, 1))
})

test_that("failure and skipped rows are left out of rates and estimate metrics", {
  aggregation <- aggregate$aggregate_results(one_of_each, hand_grid, alpha = 0.05)

  expect_identical(aggregation$n_replicates, 6L)
  expect_equal(aggregation$type_i_error, 2 / 4)
  expect_equal(aggregation$bias, 0.1)
})

test_that("mean_time_seconds is the mean run time of the rows that ran", {
  aggregation <- aggregate$aggregate_results(one_of_each, hand_grid, alpha = 0.05)

  expect_equal(aggregation$mean_time_seconds, 0.3)
})

test_that("aggregate exports an integer aggregation version", {
  expect_type(aggregate$aggregation_version, "integer")
  expect_length(aggregate$aggregation_version, 1L)
})

test_that("aggregate_results() stops on a convergence_status outside methods$convergence_statuses", {
  rows <- one_of_each
  rows$convergence_status[2L] <- "diverged"

  expect_error(aggregate$aggregate_results(rows, hand_grid, 0.05), "'diverged'")
})
