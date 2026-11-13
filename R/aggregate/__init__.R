# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: aggregate --------------------------------------------------------------------------
# Purpose: turns per-replicate result rows into one row of performance metrics per
#   scenario x method (the aggregation table).
#
# Exports:
#   aggregate_results(results, scenarios, alpha) -> data.frame
#     results: result rows (methods$result_columns; at least scenario_id, method, estimate,
#     ci_lower, ci_upper, reject, alpha, status). scenarios: the scenario grid (at least
#     scenario_id and effect, the true effect). alpha: the experiment's alpha.
#     Returns the scenario columns, then method, n_replicates, bias, mse, coverage, type_i_error
#     and power; ordered by scenario_id, then by the order of the methods in results.
#
# Metrics, over the rows of one scenario x method that count (see Invariants):
#   bias = mean(estimate - effect); mse = mean((estimate - effect)^2);
#   coverage = share of rows with ci_lower <= effect <= ci_upper; type_i_error and power = share
#   of rows with reject == TRUE. A metric is NA when no row counts towards it.
#
# Invariants:
#   - Type I error is computed only when the true effect is 0, power only when it is not; the
#     other one is NA.
#   - A row counts towards a metric when status != "failure" and it has the values the metric
#     needs. n_replicates counts every row.
#   - Not built yet (issue #4): convergence shares and run time.
# Errors:
#   - Stops when results contain more than one distinct alpha, or an alpha other than `alpha`.
#   - Stops when required columns are missing, naming them.
#   - Stops when results hold a scenario_id that is not in scenarios.
# Never:
#   - Reads or writes files (the store does that).
# Tests: tests/testthat/test-aggregate.R
# ---------------------------------------------------------------------------------------------
# nolint end

#' @export
box::use(./metrics[aggregate_results])
