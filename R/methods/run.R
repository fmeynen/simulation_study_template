# run_spec(): runs one method spec on the data of one scenario, one result row per replicate.

box::use(./columns[result_columns, fit_outputs])

quote_names <- function(x) {
  paste0("'", x, "'", collapse = ", ")
}

resolve_settings <- function(spec, settings) {
  if ("alpha" %in% c(names(spec$defaults), names(settings))) {
    stop("Method '", spec$name, "': alpha is set by the experiment (settings$alpha), not per method.",
      call. = FALSE
    )
  }
  unknown <- setdiff(names(settings), names(spec$defaults))
  if (length(unknown) > 0L) {
    known <- if (length(spec$defaults) > 0L) quote_names(names(spec$defaults)) else "none"
    stop(
      "Unknown setting(s) for method '", spec$name, "': ", quote_names(unknown),
      ". Known settings: ", known, ".",
      call. = FALSE
    )
  }
  utils::modifyList(spec$defaults, as.list(settings))
}

# One row of the fixed columns as a plain list, all NA, with the right types. Rows are lists, not
# data frames: the rows of a result unit become one data frame at the end (bind_rows()), which is
# much faster.
empty_row <- lapply(result_columns, function(type) vector(type, 1L)[NA_integer_])

# The rows of a result unit (a list of rows from run_replicate()) bound into one data frame of
# result_columns. A value of the wrong type stops here (vapply()).
bind_rows <- function(rows) {
  columns <- Map(function(name, type) {
    vapply(rows, function(row) row[[name]], vector(type, 1L), USE.NAMES = FALSE)
  }, names(result_columns), result_columns)
  as.data.frame(columns, stringsAsFactors = FALSE, optional = TRUE)
}

# The fit outputs, checked against the contract. A broken contract is a bug in the method, so it
# stops run_method() instead of becoming a failure row.
check_values <- function(spec, values) {
  unknown <- setdiff(names(values), fit_outputs)
  if (length(unknown) > 0L) {
    stop(
      "Unknown fit output(s) from method '", spec$name, "': ", quote_names(unknown),
      ". Allowed: ", quote_names(fit_outputs), ".",
      call. = FALSE
    )
  }
  for (name in names(values)) {
    if (length(values[[name]]) != 1L) {
      stop("Fit output '", name, "' from method '", spec$name, "' must be one value, not ",
        length(values[[name]]), ".",
        call. = FALSE
      )
    }
  }
}

# The gate is open when the spec has no applies() or applies() returns TRUE.
gate_open <- function(spec, data, settings) {
  if (is.null(spec$applies)) {
    return(TRUE)
  }
  open <- spec$applies(data, settings)
  if (!(isTRUE(open) || isFALSE(open))) {
    stop("applies() must return TRUE or FALSE.", call. = FALSE)
  }
  open
}

# Runs the gate and fit() inside the error boundary: list(skipped, values, error, warnings), with
# error NULL on success. Warnings are muffled and kept, also when the replicate then fails.
call_fit <- function(spec, data, settings) {
  warnings <- character()
  outcome <- withCallingHandlers(
    tryCatch(
      if (gate_open(spec, data, settings)) {
        list(skipped = FALSE, values = spec$fit(data, settings), error = NULL)
      } else {
        list(skipped = TRUE, values = NULL, error = NULL)
      },
      error = function(e) list(skipped = FALSE, values = NULL, error = conditionMessage(e))
    ),
    warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  outcome$warnings <- warnings
  outcome
}

# The precedence of a row that ran without error. NA in converged or singular is no claim.
convergence_status <- function(converged, singular, warned) {
  if (isFALSE(converged)) {
    "not_converged"
  } else if (isTRUE(singular)) {
    "converged_singular"
  } else if (warned) {
    "converged_warning"
  } else {
    "converged_ok"
  }
}

# One result row, as a list: a skipped row (keys and alpha only), a failure row or the fit's values.
run_replicate <- function(spec, data, settings) {
  start <- proc.time()[["elapsed"]]
  outcome <- call_fit(spec, data, settings)
  row <- empty_row
  if (outcome$skipped) {
    row$status <- "skipped_by_config"
    row$convergence_status <- "skipped"
  } else {
    if (is.null(outcome$error)) {
      check_values(spec, outcome$values)
      for (name in names(outcome$values)) {
        row[[name]] <- as.vector(outcome$values[[name]], mode = result_columns[[name]])
      }
      row$status <- "success"
      row$convergence_status <- convergence_status(row$converged, row$singular, length(outcome$warnings) > 0L)
    } else {
      row$status <- "failure"
      row$converged <- FALSE
      row$convergence_status <- "error"
      row$error_message <- outcome$error
    }
    row$time_seconds <- proc.time()[["elapsed"]] - start
  }
  if (length(outcome$warnings) > 0L) row$warning_message <- paste(outcome$warnings, collapse = "; ")
  row$scenario_id <- data$scenario_id[1L]
  row$replicate <- data$replicate[1L]
  row$method <- spec$name
  row$alpha <- settings$alpha
  row
}

# Replicate b runs with rng_states[[b]] as .Random.seed (b its replicate number), so its gate and
# fit() draw from its own substream only; withr restores the caller's state.
run_spec <- function(spec, data, settings, alpha, rng_states) {
  settings <- resolve_settings(spec, settings)
  settings$alpha <- alpha
  replicates <- split(data, data$replicate)
  numbers <- as.integer(names(replicates))
  stateless <- numbers[numbers < 1L | numbers > length(rng_states)]
  if (length(stateless) > 0L) {
    stop("run_method() has no RNG state for replicate(s) ", paste(stateless, collapse = ", "), ": got ",
      length(rng_states), " state(s); replicate b uses rng_states[[b]].",
      call. = FALSE
    )
  }
  rows <- withr::with_preserve_seed(
    Map(function(replicate, b) {
      assign(".Random.seed", rng_states[[b]], envir = globalenv()) # nolint: object_name_linter.
      run_replicate(spec, replicate, settings)
    }, replicates, numbers)
  )
  bind_rows(rows)
}
