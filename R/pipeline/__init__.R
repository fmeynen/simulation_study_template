# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: pipeline ---------------------------------------------------------------------------
# Purpose: runs an experiment: checks the settings and the grid, generates the data of each
#   scenario, runs every requested method on it, aggregates the result rows and saves the run.
#
# Exports:
#   run_experiment(settings)
#       -> list(experiment, run_key, run_dir, summary_csv, summary_json, results, aggregation),
#          invisibly
#     settings: the list returned by an experiment's settings(): name, grid, B, seed_base,
#     methods (registered names), method_settings (optional; per-method overrides, keyed by
#     method name), alpha and smoke (optional; TRUE for a smoke run, absent means FALSE).
#     The first five elements are the handle of store$save_run(). results: the result rows of
#     every scenario x method x replicate (methods$result_columns). aggregation:
#     aggregate$aggregate_results() of them.
#   rng_scheme_version  integer; raise by one when a change to the RNG scheme alters the draws
#
# Stored stages (store$cached()): per scenario, its generated data (kind "generated", source
#   generate$name); per scenario x method, its result rows (kind "unit", source the method).
#   Keys (never parallel, n_cores or the experiment name, so experiments share stored files):
#     generated: list(scenario = the grid row as a list, seed_base, B, generator,
#       generator_version, data_schema, rng_scheme)
#     unit: list(scenario_key = store$hash_key(generated key), method, settings =
#       methods$resolve_settings(method, overrides), method_version, alpha, results_schema,
#       convergence_status, rng_scheme)
#   A scenario's data is read or generated only when one of its units has to be computed.
#   Reused rows are returned unchanged, so a rerun gives the same result rows.
#
# Saving: store$save_run() writes the run folder and the summary under store$results_root().
#   Versions in the run key: list(methods = named list of the version of each requested
#   method (only those, so registering a method changes no key), generator, data_schema,
#   results_schema, convergence_status, aggregation, rng_scheme). The manifest's units table
#   has one row per scenario x method: scenario_id, method, method_version, status
#   ("success" when computed in this run, "skipped_existing" when reused), n_replicates,
#   n_failures (rows with status "failure"), time_seconds (elapsed time of the unit in this
#   run), scenario_key, unit_key and unit_path (relative to store$results_root()).
#
# RNG scheme (L'Ecuyer-CMRG):
#   - set.seed(seed_base) gives the base state. Scenario s owns one stream per stage:
#     generation and analysis (analysis is not used yet; for methods that draw random numbers).
#   - Replicate b uses substream b of its scenario's stream. Draws therefore do not depend on
#     B or on the order in which scenarios are processed. Streams follow scenario_id.
#
# Invariants:
#   - Serial for now (issue #8 adds parallel running).
#   - Progress messages (message()) per scenario, plus the store's "store: computing ..."
#     message per stored file it computes; the last one holds the run key, the run folder and
#     the aggregation table.
#   - An interrupted run resumes: units stored before the interruption are reused.
#   - The caller's RNG state is unchanged afterwards.
# Errors:
#   - Stops on missing or unknown settings, naming them; on B, seed_base, alpha or smoke of the
#     wrong type; on methods that are not registered; on method_settings for methods not
#     requested.
#   - Stops when the grid fails scenarios$validate_grid().
# Never:
#   - Changes the settings it is given. Writes outside store$results_root() and store$data_root().
#   - Reuses a stored unit after a change to a version, a resolved method setting or alpha
#     (each is in the unit key).
# Tests: tests/testthat/test-pipeline.R, tests/testthat/test-experiments.R
# ---------------------------------------------------------------------------------------------
# nolint end

#' @export
box::use(./run[run_experiment])

#' @export
box::use(./rng[rng_scheme_version])
