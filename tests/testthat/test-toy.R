# Tests of the toy study: the values of welch_t, wilcoxon, iterative_fit and permutation, and the methods of
# experiments/toy_two_arm.R. Delete this file with the toy parts (NEW_PROJECT.md step 6); the
# generic tests use helper-study.R instead.

box::use(R/methods, R/generate, R/scenarios)

toy_data <- function(B) {
  scenario <- scenarios$build_grid(n = 8, effect = 0.5, distribution = "normal")[1L, ]
  generate$generate_scenario(scenario, B, lecuyer_states(42L, B))
}

test_that("toy_two_arm runs welch_t, wilcoxon, iterative_fit and permutation", {
  env <- new.env()
  source(file.path(repo_root, "experiments", "toy_two_arm.R"), local = env)

  expect_identical(env$settings()$methods, c("welch_t", "wilcoxon", "iterative_fit", "permutation"))
})

test_that("the registry holds the four toy methods", {
  expect_setequal(names(methods$registry()), c("welch_t", "wilcoxon", "iterative_fit", "permutation"))
})

# One replicate by hand: every treatment value above every control value.
separated_data <- data.frame(
  scenario_id = 1L, replicate = 1L,
  arm = rep(c("control", "treatment"), each = 3L),
  y = c(1, 2, 3, 4, 5, 6)
)

test_that("wilcoxon gives a test decision only, with the exact two-sided p-value", {
  rows <- methods$run_method(
    "wilcoxon", separated_data, settings = list(), alpha = 0.15, rng_states = replicate_rng_states(separated_data)
  )

  # 2 of the choose(6, 3) = 20 rank splits are as extreme as this one.
  expect_equal(rows$p_value, 0.1)
  expect_true(rows$reject)
  expect_true(all(is.na(rows[, c("estimate", "se", "df", "ci_lower", "ci_upper")])))
  expect_identical(rows$convergence_status, "converged_ok")
})

with_outlier <- data.frame(
  scenario_id = 1L, replicate = 1L,
  arm = rep(c("control", "treatment"), each = 5L),
  y = c(1, 2, 3, 4, 5, 6, 7, 8, 9, 1000)
)

test_that("iterative_fit is the mean difference without outliers and resists an outlier", {
  # Residuals from the arm medians are -1, 0, 1, all within the Huber threshold: the means.
  clean <- methods$run_method(
    "iterative_fit", separated_data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(separated_data)
  )
  expect_equal(clean$estimate, 3, tolerance = 1e-6)
  expect_true(clean$converged)

  # The mean difference is 203; the Huber estimate stays near the difference of medians (5).
  robust <- methods$run_method(
    "iterative_fit", with_outlier, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(with_outlier)
  )
  expect_lt(abs(robust$estimate - 5), 1)
  expect_lt(robust$ci_lower, robust$estimate)
  expect_gt(robust$ci_upper, robust$estimate)
  expect_identical(robust$convergence_status, "converged_ok")
})

test_that("iterative_fit with a tiny max_iterations gives not_converged rows with a warning", {
  data <- toy_data(B = 3L)
  rows <- methods$run_method(
    "iterative_fit", data, list(max_iterations = 1L), alpha = 0.05, rng_states = replicate_rng_states(data)
  )

  expect_identical(rows$status, rep("success", 3L))
  expect_identical(rows$converged, rep(FALSE, 3L))
  expect_identical(rows$convergence_status, rep("not_converged", 3L))
  expect_match(rows$warning_message, "max_iterations")
})

test_that("iterative_fit skips replicates with more than max_n observations per arm", {
  data <- toy_data(B = 2L)
  rows <- methods$run_method(
    "iterative_fit", data, list(max_n = 5), alpha = 0.05, rng_states = replicate_rng_states(data)
  )

  expect_identical(rows$status, rep("skipped_by_config", 2L))
  expect_identical(rows$convergence_status, rep("skipped", 2L))
})

# Slow: each toy method's test holds its level under the null. B = 2000 gives a Monte Carlo SE of
# about 0.005 at alpha = 0.05; the bounds are about 3 SEs.
for (name in c("welch_t", "wilcoxon", "iterative_fit", "permutation")) {
  test_that(paste0(name, ": type I error is near alpha under the null (normal, n = 30 per arm)"), {
    skip_if_not_slow()
    B <- 2000L
    scenario <- scenarios$build_grid(n = 30, effect = 0, distribution = "normal")[1L, ]
    data <- generate$generate_scenario(scenario, B, lecuyer_states(2026L, B))

    rows <- methods$run_method(name, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data))

    expect_identical(rows$status, rep("success", B))
    rate <- mean(rows$reject)
    expect_gt(rate, 0.035)
    expect_lt(rate, 0.065)
  })
}

test_that("iterative_fit is singular when no residual of an arm is within the Huber threshold", {
  # Control residuals are -10 and 10; the pooled MAD is 1.4826 * 2, so k * scale is about 4.
  data <- data.frame(
    scenario_id = 1L, replicate = 1L,
    arm = c("control", "control", rep("treatment", 7L)),
    y = c(-10, 10, 1:7)
  )

  rows <- methods$run_method(
    "iterative_fit", data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
  )

  expect_true(rows$singular)
  expect_identical(rows$convergence_status, "converged_singular")
  expect_equal(rows$estimate, 4)
  expect_true(all(is.na(rows[, c("se", "ci_lower", "ci_upper", "p_value", "reject")])))
})

test_that("iterative_fit gives a failure row that names the problem when an arm is empty", {
  data <- data.frame(scenario_id = 1L, replicate = 1L, arm = "control", y = c(1, 2, 3))

  rows <- methods$run_method(
    "iterative_fit", data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
  )

  expect_identical(rows$status, "failure")
  expect_match(rows$error_message, "both arms")
})

test_that("permutation gives the mean difference and a permutation p-value near the exact one", {
  data <- separated_data
  rows <- methods$run_method(
    "permutation", data, list(n_permutations = 999L), alpha = 0.15, rng_states = replicate_rng_states(data)
  )

  expect_equal(rows$estimate, 3)
  # 2 of the choose(6, 3) = 20 label splits give |difference| >= 3; the p-value is on the 1 / 1000 grid.
  expect_lt(abs(rows$p_value - 0.1), 0.03)
  expect_equal(rows$p_value * 1000, round(rows$p_value * 1000))
  expect_identical(rows$reject, rows$p_value < 0.15)
  expect_identical(rows$convergence_status, "converged_ok")
})

test_that("permutation's rows depend only on the replicates' RNG states", {
  data <- toy_data(B = 3L)
  run <- function(seed) {
    rows <- methods$run_method("permutation", data, list(), alpha = 0.05, rng_states = replicate_rng_states(data, seed))
    rows$time_seconds <- NULL
    rows
  }

  expect_identical(run(1L), run(1L))
  expect_false(identical(run(1L)$p_value, run(2L)$p_value))
})

test_that("permutation gives a failure row that names the problem when an arm is empty", {
  data <- data.frame(scenario_id = 1L, replicate = 1L, arm = "control", y = c(1, 2, 3))

  rows <- methods$run_method("permutation", data, list(), alpha = 0.05, rng_states = replicate_rng_states(data))

  expect_identical(rows$status, "failure")
  expect_match(rows$error_message, "both arms")
})
