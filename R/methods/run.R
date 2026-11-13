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

# One row of the fixed columns, all NA, with the right types.
empty_row <- function() {
  row <- lapply(result_columns, function(type) vector(type, 1L)[NA_integer_])
  as.data.frame(row, stringsAsFactors = FALSE)
}

fit_replicate <- function(spec, data, settings) {
  start <- proc.time()[["elapsed"]]
  values <- spec$fit(data, settings)
  unknown <- setdiff(names(values), fit_outputs)
  if (length(unknown) > 0L) {
    stop(
      "Unknown fit output(s) from method '", spec$name, "': ", quote_names(unknown),
      ". Allowed: ", quote_names(fit_outputs), ".",
      call. = FALSE
    )
  }
  row <- empty_row()
  for (name in names(values)) {
    if (length(values[[name]]) != 1L) {
      stop("Fit output '", name, "' from method '", spec$name, "' must be one value, not ",
        length(values[[name]]), ".",
        call. = FALSE
      )
    }
    row[[name]] <- as.vector(values[[name]], mode = result_columns[[name]])
  }
  row$scenario_id <- data$scenario_id[1L]
  row$replicate <- data$replicate[1L]
  row$method <- spec$name
  row$alpha <- settings$alpha
  row$status <- "success"
  row$convergence_status <- "converged_ok"
  row$time_seconds <- proc.time()[["elapsed"]] - start
  row
}

run_spec <- function(spec, data, settings, alpha) {
  settings <- resolve_settings(spec, settings)
  settings$alpha <- alpha
  replicates <- split(data, data$replicate)
  rows <- do.call(rbind, lapply(replicates, function(replicate) fit_replicate(spec, replicate, settings)))
  rownames(rows) <- NULL
  rows
}
