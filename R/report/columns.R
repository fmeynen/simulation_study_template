# The column roles of a summary: scenario columns before `method`, metric columns after it.

# A column name for an error message: 'name' for one string, deparsed otherwise.
show_name <- function(x) {
  if (is.character(x) && length(x) == 1L && !is.na(x)) paste0("'", x, "'") else paste(deparse(x), collapse = " ")
}

quote_all <- function(x) {
  paste0("'", x, "'", collapse = ", ")
}

split_columns <- function(summary) {
  at <- match("method", names(summary))
  if (is.na(at)) stop("The summary has no 'method' column.", call. = FALSE)
  after <- names(summary)[-seq_len(at)]
  list(
    scenario = names(summary)[seq_len(at - 1L)],
    metrics = after[vapply(summary[after], is.numeric, logical(1L))]
  )
}

check_metric <- function(summary, metric) {
  columns <- split_columns(summary)
  if (!(is.character(metric) && length(metric) == 1L && metric %in% columns$metrics)) {
    stop(
      show_name(metric), " is not a metric column of the summary. Metric columns: ", quote_all(columns$metrics), ".",
      call. = FALSE
    )
  }
  columns
}
