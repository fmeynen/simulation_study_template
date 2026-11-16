# Every method in registry() satisfies the method contract (TEMPLATE_DESIGN.md Section 5). The
# data are B replicates of the first scenario of study_grid() (helper-study.R); tests of the toy
# methods' values are in test-toy.R.

box::use(R/methods, R/generate)

contract_data <- function(B = 4L) {
  generate$generate_scenario(study_grid()[1L, ], B, lecuyer_states(42L, B))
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
    data <- contract_data(B = 4L)
    rows <- methods$run_method(
      name, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
    )

    expect_identical(names(rows), names(methods$result_columns))
    expect_identical(vapply(rows, typeof, character(1L)), methods$result_columns)
    expect_identical(rows$replicate, 1:4)
    expect_identical(rows$scenario_id, rep(1L, 4L))
    expect_identical(rows$method, rep(name, 4L))
  })

  test_that(paste0(name, ": alpha is recorded on every row and used for the test decision"), {
    data <- contract_data(B = 4L)
    for (alpha in c(0.01, 0.5)) {
      rows <- methods$run_method(name, data, settings = list(), alpha = alpha, rng_states = replicate_rng_states(data))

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

    data <- contract_data(B = 3L)
    rows <- methods$run_method(
      broken, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
    )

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

    data <- contract_data(B = 2L)
    rows <- expect_no_warning(methods$run_method(
      noisy, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
    ))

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

    data <- contract_data(B = 3L)
    rows <- methods$run_method(
      gated, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
    )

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

      data <- contract_data(B = 2L)
      rows <- methods$run_method(
        claimed, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
      )

      expect_identical(rows$convergence_status, rep(case$status, 2L), info = case$status)
    }
  })

  test_that(paste0(name, ": its own rows have a convergence_status that fits their columns"), {
    data <- contract_data(B = 4L)
    rows <- methods$run_method(
      name, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
    )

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
# Its estimate is the number of data rows of the replicate, so it works on any generator's data.
scaled_spec <- list(
  name = "scaled_row_count",
  version = 1L,
  defaults = list(scale = 1, offset = 0),
  fit = function(data, settings) {
    list(estimate = settings$scale * nrow(data) + settings$offset)
  }
)

test_that("run_method() merges the method's defaults with the overrides", {
  data <- contract_data(B = 2L)

  plain <- methods$run_method(
    scaled_spec, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
  )
  scaled <- methods$run_method(
    scaled_spec, data, settings = list(scale = 2), alpha = 0.05, rng_states = replicate_rng_states(data)
  )

  expect_equal(scaled$estimate, 2 * plain$estimate)
})

test_that("run_method() leaves NA in the columns a method does not return", {
  data <- contract_data(B = 2L)
  rows <- methods$run_method(
    scaled_spec, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
  )

  expect_identical(rows$se, rep(NA_real_, 2L))
  expect_identical(rows$reject, rep(NA, 2L))
  expect_identical(rows$converged, rep(NA, 2L))
  expect_identical(rows$singular, rep(NA, 2L))
})

test_that("run_method() passes alpha to fit() as settings$alpha", {
  spec <- scaled_spec
  spec$fit <- function(data, settings) list(estimate = settings$alpha)

  data <- contract_data(B = 2L)
  rows <- methods$run_method(
    spec, data, settings = list(), alpha = 0.1, rng_states = replicate_rng_states(data)
  )

  expect_identical(rows$estimate, c(0.1, 0.1))
})

test_that("run_method() stops on unknown settings, an alpha setting and unknown fit outputs", {
  data <- contract_data(B = 2L)

  expect_error(methods$run_method(
    scaled_spec, data, list(scael = 2), 0.05, rng_states = replicate_rng_states(data)
  ), "Unknown setting.*'scael'")
  expect_error(methods$run_method(
    scaled_spec, data, list(alpha = 0.1), 0.05, rng_states = replicate_rng_states(data)
  ), "alpha")

  spec <- scaled_spec
  spec$fit <- function(data, settings) list(estimat = 1)
  expect_error(methods$run_method(
    spec, data, list(), 0.05, rng_states = replicate_rng_states(data)
  ), "Unknown fit output.*'estimat'")

  spec$fit <- function(data, settings) list(estimate = c(1, 2))
  expect_error(methods$run_method(
    spec, data, list(), 0.05, rng_states = replicate_rng_states(data)
  ), "'estimate'.*one value")
})

test_that("run_method() stops on a method name that is not registered, listing the registered ones", {
  data <- contract_data()
  expect_error(
    methods$run_method("no_such_method", data, list(), 0.05, replicate_rng_states(data)),
    paste0("'no_such_method'.*", study_methods[[1L]])
  )
})

test_that("resolve_settings() gives the defaults merged with the overrides, with the checks of run_method()", {
  expect_identical(methods$resolve_settings(scaled_spec, list()), scaled_spec$defaults)
  expect_identical(
    methods$resolve_settings(scaled_spec, list(scale = 2)),
    utils::modifyList(scaled_spec$defaults, list(scale = 2))
  )
  overridden <- names(study_override)
  expect_identical(
    methods$resolve_settings(overridden, study_override[[1L]]),
    utils::modifyList(methods$registry()[[overridden]]$defaults, study_override[[1L]])
  )
  expect_error(methods$resolve_settings(scaled_spec, list(scael = 2)), "Unknown setting.*'scael'")
  expect_error(methods$resolve_settings(scaled_spec, list(alpha = 0.1)), "alpha")
  expect_error(methods$resolve_settings("no_such_method", list()), paste0("'no_such_method'.*", study_methods[[1L]]))
})

test_that("the registry holds the study methods", {
  expect_true(all(study_methods %in% names(methods$registry())))
})

test_that("an error in the gate, or a gate that is not TRUE or FALSE, gives a failure row", {
  spec <- scaled_spec
  spec$applies <- function(data, settings) if (data$replicate[1L] == 1L) stop("gate broke") else NA

  data <- contract_data(B = 2L)
  rows <- methods$run_method(
    spec, data, settings = list(), alpha = 0.05, rng_states = replicate_rng_states(data)
  )

  expect_identical(rows$status, c("failure", "failure"))
  expect_identical(rows$error_message[1L], "gate broke")
  expect_match(rows$error_message[2L], "applies() must return TRUE or FALSE", fixed = TRUE)
})

test_that("replicate b's fit() draws from rng_states[[b]] only, whatever B and the caller's state", {
  states <- lecuyer_states(5L, 4L)

  set.seed(1L)
  four <- methods$run_method(drawing_spec, contract_data(B = 4L), list(), 0.05, rng_states = states)
  set.seed(2L)
  two <- methods$run_method(drawing_spec, contract_data(B = 2L), list(), 0.05, rng_states = states[1:2])

  expect_identical(four$estimate, first_draws(states))
  expect_identical(two$estimate, four$estimate[1:2])
})

test_that("replicate b gets rng_states[[b]] by its number, so a subset of replicates reruns the same draws", {
  data <- contract_data(B = 4L)
  states <- lecuyer_states(5L, 4L)

  subset <- methods$run_method(drawing_spec, data[data$replicate %in% 3:4, ], list(), 0.05, rng_states = states)

  expect_identical(subset$replicate, 3:4)
  expect_identical(subset$estimate, first_draws(states)[3:4])
})

test_that("applies() runs with the replicate's RNG state, and fit() carries on its stream", {
  spec <- drawing_spec
  spec$applies <- function(data, settings) stats::runif(1L) < 2
  states <- lecuyer_states(5L, 2L)

  rows <- methods$run_method(spec, contract_data(B = 2L), list(), 0.05, rng_states = states)

  second_draws <- withr::with_preserve_seed(vapply(states, function(state) {
    assign(".Random.seed", state, envir = globalenv()) # nolint: object_name_linter.
    stats::runif(1L)
    stats::rnorm(1L)
  }, numeric(1L)))
  expect_identical(rows$estimate, second_draws)
})

test_that("run_method() leaves the caller's RNG state unchanged, also when fit() draws", {
  withr::local_seed(9L)
  before <- .Random.seed

  methods$run_method(drawing_spec, contract_data(B = 3L), list(), 0.05, rng_states = lecuyer_states(5L, 3L))

  expect_identical(.Random.seed, before)
})

test_that("run_method() stops when a replicate has no RNG state", {
  expect_error(
    methods$run_method(drawing_spec, contract_data(B = 3L), list(), 0.05, rng_states = lecuyer_states(5L, 2L)),
    "no RNG state for replicate(s) 3", fixed = TRUE
  )
})
