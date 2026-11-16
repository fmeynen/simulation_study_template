# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: report -----------------------------------------------------------------------------
# Purpose: loads stored results for reports, and turns them into tables and plots. Reports in
#   reports/ use only this module (TEMPLATE_DESIGN.md Section 9, "Loading results in reports").
#
# Exports:
#   load_results(experiment, settings, level = "summary") -> data.frame
#     experiment: the experiment's name. settings: the list its settings() returns (or
#     settings(smoke = TRUE)). Finds the run by its run key, store$run_key(settings,
#     pipeline$run_versions(settings)), so the settings and the current code pick the run.
#     level "summary": the summary (the aggregation table); a full run's summary is committed,
#     so this works on any clone. level "replicate": the result rows of the run folder
#     (local only), with the scenario columns of the grid in front (scenario_id, the scenario
#     parameters, then the other result columns).
#   table_metric(summary, metric) -> data.frame
#     summary: a summary-level table. One row per scenario where at least one method has a
#     value of `metric` (the scenario columns without scenario_id, in summary order), then one
#     column per method (in order of first appearance) holding `metric`.
#   plot_metric(summary, metric, x = "n") -> ggplot
#     `metric` against the scenario column `x`, one line and colour per method (legend in order
#     of first appearance), faceted by the other scenario columns that vary among the rows with
#     a value. Rows where `metric` is NA are left out. Uses theme_report().
#   theme_report() -> ggplot theme, shared by every plot of the reports.
#
# Column roles in a summary: the columns before `method` are the scenario columns (scenario_id
#   and the scenario parameters, aggregate$aggregate_results() puts them first); the numeric
#   columns after it are metrics.
#
# Invariants:
#   - A stored run made with other settings or other versions has another run key, so it is
#     never loaded.
# Errors:
#   - load_results() stops when settings$name is not `experiment`, on an unknown level, and
#     when the summary or run folder is missing (the store's error: it names the run and says
#     to run experiments/<experiment>.R first).
#   - table_metric() and plot_metric() stop on a summary without a method column, on a metric
#     that is not a metric column, and plot_metric() on an x that is not a scenario column or
#     a metric with no value; each names the column.
# Never:
#   - Runs a method, generates data, aggregates or writes files: reports never compute.
# Tests: tests/testthat/test-report.R
# ---------------------------------------------------------------------------------------------
# nolint end

#' @export
box::use(./load[load_results])

#' @export
box::use(./tables[table_metric])

#' @export
box::use(./plots[plot_metric, theme_report])
