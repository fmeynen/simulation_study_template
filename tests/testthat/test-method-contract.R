# Every method in registry() satisfies the method contract (TEMPLATE_DESIGN.md Section 5).

box::use(R/methods, R/generate, R/scenarios)

contract_data <- function(B = 4L) {
  scenario <- scenarios$build_grid(n = 8, effect = 0.5, distribution = "normal")[1L, ]
  generate$generate_scenario(scenario, B, lecuyer_states(42L, B))
}

for (name in names(methods$registry())) {
  spec <- methods$registry()[[name]]

  test_that(paste0(name, ": the spec has its registry name, an integer version, defaults and fit"), {
    expect_identical(spec$name, name)
    expect_type(spec$version, "integer")
    expect_length(spec$version, 1L)
    expect_type(spec$defaults, "list")
    expect_type(spec$fit, "closure")
  })

  test_that(paste0(name, ": run_method() returns one row per replicate with the fixed columns and types"), {
    rows <- methods$run_method(name, contract_data(B = 4L), settings = list(), alpha = 0.05)

    expect_identical(names(rows), names(methods$result_columns))
    expect_identical(vapply(rows, typeof, character(1L)), methods$result_columns)
    expect_identical(rows$replicate, 1:4)
    expect_identical(rows$scenario_id, rep(1L, 4L))
    expect_identical(rows$method, rep(name, 4L))
  })

  test_that(paste0(name, ": alpha is recorded on every row and used for the test decision"), {
    data <- contract_data(B = 4L)
    for (alpha in c(0.01, 0.5)) {
      rows <- methods$run_method(name, data, settings = list(), alpha = alpha)

      expect_identical(rows$alpha, rep(alpha, 4L))
      decided <- !is.na(rows$p_value) & !is.na(rows$reject)
      expect_identical(rows$reject[decided], rows$p_value[decided] < alpha)
    }
  })

  test_that(paste0(name, ": an error in fit() gives a failure row and the other replicates carry on"), {
    broken <- spec
    broken$fit <- function(data, settings) {
      if (data$replicate[1L] == 2L) stop("injected failure")
      spec$fit(data, settings)
    }

    rows <- methods$run_method(broken, contract_data(B = 3L), settings = list(), alpha = 0.05)

    expect_identical(vapply(rows, typeof, character(1L)), methods$result_columns)
    expect_identical(rows$status, c("success", "failure", "success"))
    expect_identical(rows$converged[2L], FALSE)
    expect_identical(rows$convergence_status[2L], "error")
    expect_identical(rows$error_message, c(NA, "injected failure", NA))
    expect_true(is.na(rows$estimate[2L]) && is.na(rows$p_value[2L]) && is.na(rows$reject[2L]))
    expect_identical(rows$replicate, 1:3)
    expect_false(anyNA(rows$time_seconds))
  })

  test_that(paste0(name, ": warnings are captured in warning_message, also on failure rows"), {
    noisy <- spec
    noisy$fit <- function(data, settings) {
      warning("first warning")
      warning("second warning")
      if (data$replicate[1L] == 2L) stop("injected failure")
      spec$fit(data, settings)
    }

    rows <- expect_no_warning(methods$run_method(noisy, contract_data(B = 2L), settings = list(), alpha = 0.05))

    expect_identical(rows$warning_message, rep("first warning; second warning", 2L))
    expect_identical(rows$status, c("success", "failure"))
  })

  test_that(paste0(name, ": a closed applicability gate gives skipped_by_config, not a failure"), {
    gated <- spec
    gated$applies <- function(data, settings) data$replicate[1L] != 2L
    gated$fit <- function(data, settings) {
      if (data$replicate[1L] == 2L) stop("fit() must not run on a skipped replicate")
      spec$fit(data, settings)
    }

    rows <- methods$run_method(gated, contract_data(B = 3L), settings = list(), alpha = 0.05)

    expect_identical(vapply(rows, typeof, character(1L)), methods$result_columns)
    expect_identical(rows$status, c("success", "skipped_by_config", "success"))
    expect_identical(rows$convergence_status[2L], "skipped")
    value_columns <- c("estimate", "p_value", "reject", "converged", "error_message", "time_seconds")
    expect_true(all(is.na(rows[2L, value_columns])))
    expect_identical(rows$alpha[2L], 0.05)
  })

  # Each case: what fit() claims, whether it warns, and the status the precedence gives.
  precedence_cases <- list(
    list(converged = FALSE, singular = TRUE, warn = TRUE, status = "not_converged"),
    list(converged = TRUE, singular = TRUE, warn = TRUE, status = "converged_singular"),
    list(converged = TRUE, singular = FALSE, warn = TRUE, status = "converged_warning"),
    list(converged = TRUE, singular = FALSE, warn = FALSE, status = "converged_ok"),
    list(converged = NA, singular = NA, warn = FALSE, status = "converged_ok")
  )

  test_that(paste0(name, ": convergence_status follows error > not_converged > singular > warning > ok"), {
    for (case in precedence_cases) {
      claimed <- spec
      claimed$fit <- function(data, settings) {
        values <- spec$fit(data, settings)
        if (case$warn) warning("injected warning")
        values$converged <- case$converged
        values$singular <- case$singular
        values
      }

      rows <- methods$run_method(claimed, contract_data(B = 2L), settings = list(), alpha = 0.05)

      expect_identical(rows$convergence_status, rep(case$status, 2L), info = case$status)
    }
  })

  test_that(paste0(name, ": its own rows have a convergence_status that fits their columns"), {
    rows <- methods$run_method(name, contract_data(B = 4L), settings = list(), alpha = 0.05)

    expected <- ifelse(!rows$converged, "not_converged",
      ifelse(rows$singular, "converged_singular",
        ifelse(!is.na(rows$warning_message), "converged_warning", "converged_ok")
      )
    )
    expect_identical(rows$convergence_status, expected)
    expect_true(all(rows$convergence_status %in% methods$convergence_statuses))
  })
}

# run_method() on a method spec that is not registered: the merge of defaults with overrides.
scaled_spec <- list(
  name = "scaled_mean_difference",
  version = 1L,
  defaults = list(scale = 1, offset = 0),
  fit = function(data, settings) {
    y <- data$y
    treatment <- data$arm == "treatment"
    list(estimate = settings$scale * (mean(y[treatment]) - mean(y[!treatment])) + settings$offset)
  }
)

test_that("run_method() merges the method's defaults with the overrides", {
  data <- contract_data(B = 2L)

  plain <- methods$run_method(scaled_spec, data, settings = list(), alpha = 0.05)
  scaled <- methods$run_method(scaled_spec, data, settings = list(scale = 2), alpha = 0.05)

  expect_equal(scaled$estimate, 2 * plain$estimate)
})

test_that("run_method() leaves NA in the columns a method does not return", {
  rows <- methods$run_method(scaled_spec, contract_data(B = 2L), settings = list(), alpha = 0.05)

  expect_identical(rows$se, rep(NA_real_, 2L))
  expect_identical(rows$reject, rep(NA, 2L))
  expect_identical(rows$converged, rep(NA, 2L))
  expect_identical(rows$singular, rep(NA, 2L))
})

test_that("run_method() passes alpha to fit() as settings$alpha", {
  spec <- scaled_spec
  spec$fit <- function(data, settings) list(estimate = settings$alpha)

  rows <- methods$run_method(spec, contract_data(B = 2L), settings = list(), alpha = 0.1)

  expect_identical(rows$estimate, c(0.1, 0.1))
})

test_that("run_method() stops on unknown settings, an alpha setting and unknown fit outputs", {
  data <- contract_data(B = 2L)

  expect_error(methods$run_method(scaled_spec, data, list(scael = 2), 0.05), "Unknown setting.*'scael'")
  expect_error(methods$run_method(scaled_spec, data, list(alpha = 0.1), 0.05), "alpha")

  spec <- scaled_spec
  spec$fit <- function(data, settings) list(estimat = 1)
  expect_error(methods$run_method(spec, data, list(), 0.05), "Unknown fit output.*'estimat'")

  spec$fit <- function(data, settings) list(estimate = c(1, 2))
  expect_error(methods$run_method(spec, data, list(), 0.05), "'estimate'.*one value")
})

test_that("run_method() stops on a method name that is not registered, listing the registered ones", {
  expect_error(methods$run_method("welch", contract_data(), list(), 0.05), "'welch'.*welch_t")
})

test_that("resolve_settings() gives the defaults merged with the overrides, with the checks of run_method()", {
  expect_identical(methods$resolve_settings(scaled_spec, list()), scaled_spec$defaults)
  expect_identical(
    methods$resolve_settings(scaled_spec, list(scale = 2)),
    utils::modifyList(scaled_spec$defaults, list(scale = 2))
  )
  expect_identical(
    methods$resolve_settings("iterative_fit", list(max_iterations = 5L))$max_iterations,
    5L
  )
  expect_error(methods$resolve_settings(scaled_spec, list(scael = 2)), "Unknown setting.*'scael'")
  expect_error(methods$resolve_settings(scaled_spec, list(alpha = 0.1)), "alpha")
  expect_error(methods$resolve_settings("welch", list()), "'welch'.*welch_t")
})

test_that("the registry holds the three toy methods", {
  expect_setequal(names(methods$registry()), c("welch_t", "wilcoxon", "iterative_fit"))
})

# One replicate by hand: every treatment value above every control value.
separated_data <- data.frame(
  scenario_id = 1L, replicate = 1L,
  arm = rep(c("control", "treatment"), each = 3L),
  y = c(1, 2, 3, 4, 5, 6)
)

test_that("wilcoxon gives a test decision only, with the exact two-sided p-value", {
  rows <- methods$run_method("wilcoxon", separated_data, settings = list(), alpha = 0.15)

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
  clean <- methods$run_method("iterative_fit", separated_data, settings = list(), alpha = 0.05)
  expect_equal(clean$estimate, 3, tolerance = 1e-6)
  expect_true(clean$converged)

  # The mean difference is 203; the Huber estimate stays near the difference of medians (5).
  robust <- methods$run_method("iterative_fit", with_outlier, settings = list(), alpha = 0.05)
  expect_lt(abs(robust$estimate - 5), 1)
  expect_lt(robust$ci_lower, robust$estimate)
  expect_gt(robust$ci_upper, robust$estimate)
  expect_identical(robust$convergence_status, "converged_ok")
})

test_that("iterative_fit with a tiny max_iterations gives not_converged rows with a warning", {
  rows <- methods$run_method("iterative_fit", contract_data(B = 3L), list(max_iterations = 1L), alpha = 0.05)

  expect_identical(rows$status, rep("success", 3L))
  expect_identical(rows$converged, rep(FALSE, 3L))
  expect_identical(rows$convergence_status, rep("not_converged", 3L))
  expect_match(rows$warning_message, "max_iterations")
})

test_that("iterative_fit skips replicates with more than max_n observations per arm", {
  rows <- methods$run_method("iterative_fit", contract_data(B = 2L), list(max_n = 5), alpha = 0.05)

  expect_identical(rows$status, rep("skipped_by_config", 2L))
  expect_identical(rows$convergence_status, rep("skipped", 2L))
})

# Slow: each method's test holds its level under the null. B = 2000 gives a Monte Carlo SE of
# about 0.005 at alpha = 0.05; the bounds are about 3 SEs.
for (name in names(methods$registry())) {
  test_that(paste0(name, ": type I error is near alpha under the null (normal, n = 30 per arm)"), {
    skip_if_not_slow()
    B <- 2000L
    scenario <- scenarios$build_grid(n = 30, effect = 0, distribution = "normal")[1L, ]
    data <- generate$generate_scenario(scenario, B, lecuyer_states(2026L, B))

    rows <- methods$run_method(name, data, settings = list(), alpha = 0.05)

    expect_identical(rows$status, rep("success", B))
    rate <- mean(rows$reject)
    expect_gt(rate, 0.035)
    expect_lt(rate, 0.065)
  })
}

test_that("an error in the gate, or a gate that is not TRUE or FALSE, gives a failure row", {
  spec <- scaled_spec
  spec$applies <- function(data, settings) if (data$replicate[1L] == 1L) stop("gate broke") else NA

  rows <- methods$run_method(spec, contract_data(B = 2L), settings = list(), alpha = 0.05)

  expect_identical(rows$status, c("failure", "failure"))
  expect_identical(rows$error_message[1L], "gate broke")
  expect_match(rows$error_message[2L], "applies() must return TRUE or FALSE", fixed = TRUE)
})

test_that("iterative_fit is singular when no residual of an arm is within the Huber threshold", {
  # Control residuals are -10 and 10; the pooled MAD is 1.4826 * 2, so k * scale is about 4.
  data <- data.frame(
    scenario_id = 1L, replicate = 1L,
    arm = c("control", "control", rep("treatment", 7L)),
    y = c(-10, 10, 1:7)
  )

  rows <- methods$run_method("iterative_fit", data, settings = list(), alpha = 0.05)

  expect_true(rows$singular)
  expect_identical(rows$convergence_status, "converged_singular")
  expect_equal(rows$estimate, 4)
  expect_true(all(is.na(rows[, c("se", "ci_lower", "ci_upper", "p_value", "reject")])))
})

test_that("iterative_fit gives a failure row that names the problem when an arm is empty", {
  data <- data.frame(scenario_id = 1L, replicate = 1L, arm = "control", y = c(1, 2, 3))

  rows <- methods$run_method("iterative_fit", data, settings = list(), alpha = 0.05)

  expect_identical(rows$status, "failure")
  expect_match(rows$error_message, "both arms")
})
