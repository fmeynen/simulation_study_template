# Module: pipeline ---------------------------------------------------------------------------
# Purpose: runs an experiment: checks the settings and the grid, generates the data of each
#   scenario, runs every requested method on it and aggregates the result rows.
#
# Exports:
#   run_experiment(settings) -> list(results, aggregation), invisibly
#     settings: the list returned by an experiment's settings(): name, grid, B, seed_base,
#     methods (registered names), method_settings (optional; per-method overrides, keyed by
#     method name) and alpha. results: the result rows of every scenario x method x replicate
#     (methods$result_columns). aggregation: aggregate$aggregate_results() of them.
#
# RNG scheme (L'Ecuyer-CMRG):
#   - set.seed(seed_base) gives the base state. Scenario s owns one stream per stage:
#     generation and analysis (analysis is not used yet; for methods that draw random numbers).
#   - Replicate b uses substream b of its scenario's stream. Draws therefore do not depend on
#     B or on the order in which scenarios are processed. Streams follow scenario_id.
#
# Invariants:
#   - Serial and in memory for now: nothing is written to disk (issues #6 to #8 add the store
#     and parallel running).
#   - Progress messages (message()) per scenario; the last one holds the aggregation table.
#   - The caller's RNG state is unchanged afterwards.
# Errors:
#   - Stops on missing or unknown settings, naming them; on B, seed_base or alpha of the wrong
#     type; on methods that are not registered; on method_settings for methods not requested.
#   - Stops when the grid fails scenarios$validate_grid().
# Never:
#   - Changes the settings it is given.
# Tests: tests/testthat/test-pipeline.R, tests/testthat/test-experiments.R
# ---------------------------------------------------------------------------------------------

#' @export
box::use(./run[run_experiment])
