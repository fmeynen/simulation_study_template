# Report tables: reshape a summary, never compute a metric.

box::use(./columns[check_metric])

table_metric <- function(summary, metric) {
  columns <- check_metric(summary, metric)
  keys <- setdiff(columns$scenario, "scenario_id")
  scenario_ids <- unique(summary$scenario_id)
  first <- match(scenario_ids, summary$scenario_id)
  table <- summary[first, keys, drop = FALSE]
  for (method in unique(summary$method)) {
    rows <- summary$method == method
    table[[method]] <- summary[[metric]][rows][match(scenario_ids, summary$scenario_id[rows])]
  }
  # Keep the scenarios where at least one method has a value (type I error only exists for a
  # true effect of 0, power only for others).
  table <- table[rowSums(!is.na(table[unique(summary$method)])) > 0L, , drop = FALSE]
  rownames(table) <- NULL
  table
}
