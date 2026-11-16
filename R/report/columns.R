# The column roles of an aggregation table (scenario columns before `method`, metric columns
# after it) and the argument checks of the report module.

# A value for an error message: 'value' for one string, deparsed otherwise.
show_name <- function(x) {
  if (is.character(x) && length(x) == 1L && !is.na(x)) paste0("'", x, "'") else paste(deparse(x), collapse = " ")
}

# Stops unless `value` is one of `choices`: "<value> is not <what>. <Label>: <choices>."
check_choice <- function(value, choices, what, label) {
  if (!(is.character(value) && length(value) == 1L && value %in% choices)) {
    stop(show_name(value), " is not ", what, ". ", label, ": ", paste0("'", choices, "'", collapse = ", "), ".",
      call. = FALSE
    )
  }
  invisible(value)
}

split_columns <- function(aggregation) {
  at <- match("method", names(aggregation))
  if (is.na(at)) stop("The aggregation table has no 'method' column.", call. = FALSE)
  after <- names(aggregation)[-seq_len(at)]
  scenario <- names(aggregation)[seq_len(at - 1L)]
  list(
    parameters = setdiff(scenario, "scenario_id"),
    metrics = after[vapply(aggregation[after], is.numeric, logical(1L))]
  )
}

check_metric <- function(aggregation, metric) {
  columns <- split_columns(aggregation)
  check_choice(metric, columns$metrics, "a metric column of the aggregation table", "Metric columns")
  columns
}
