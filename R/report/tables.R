# Report tables: reshape an aggregation table, never compute a metric.

box::use(./columns[check_metric])

table_metric <- function(aggregation, metric) {
  columns <- check_metric(aggregation, metric)
  scenario_ids <- unique(aggregation$scenario_id)
  first <- match(scenario_ids, aggregation$scenario_id)
  table <- aggregation[first, columns$parameters, drop = FALSE]
  for (method in unique(aggregation$method)) {
    rows <- aggregation$method == method
    table[[method]] <- aggregation[[metric]][rows][match(scenario_ids, aggregation$scenario_id[rows])]
  }
  # Keep the scenarios where at least one method has a value (type I error only exists for a
  # true effect of 0, power only for others).
  table <- table[rowSums(!is.na(table[unique(aggregation$method)])) > 0L, , drop = FALSE]
  rownames(table) <- NULL
  table
}
