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
