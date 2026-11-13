# The fixed result columns: name -> type. Every result row has exactly these, in this order.

result_columns <- c(
  scenario_id = "integer",
  replicate = "integer",
  method = "character",
  estimate = "double",
  se = "double",
  df = "double",
  ci_lower = "double",
  ci_upper = "double",
  p_value = "double",
  reject = "logical",
  alpha = "double",
  status = "character",
  converged = "logical",
  singular = "logical",
  convergence_status = "character",
  warning_message = "character",
  error_message = "character",
  time_seconds = "double"
)

# The columns fit() may return; run_method() fills the others.
fit_outputs <- c("estimate", "se", "df", "ci_lower", "ci_upper", "p_value", "reject", "converged", "singular")

# Raise by one when result_columns or their meaning change.
results_schema_version <- 2L

# The values of convergence_status. A row that ran gets the first of error, not_converged,
# converged_singular, converged_warning and converged_ok that applies; a row skipped by an
# applicability gate gets skipped.
convergence_statuses <- c(
  "error", "not_converged", "converged_singular", "converged_warning", "converged_ok", "skipped"
)

# Raise by one when convergence_statuses, their precedence or their meaning change.
convergence_status_version <- 1L
