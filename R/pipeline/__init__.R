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
#     method name), alpha, smoke (optional; TRUE for a smoke run, absent means FALSE),
#     parallel (optional; TRUE runs on a PSOCK cluster, absent means FALSE) and n_cores
#     (optional; the number of workers when parallel, absent means default_n_cores()).
#     The first five elements are the handle of store$save_run(). results: the result rows of
#     every scenario x method x replicate (methods$result_columns). aggregation:
#     aggregate$aggregate_results() of them.
#   run_versions(settings) -> list
#     The versions in the run key of a run with these settings (see Saving), from the current
#     code. store$run_key(settings, run_versions(settings)) is the key run_experiment() saves
#     the run under; reports use it to find the run. Stops on a method that is not registered.
#   default_n_cores() -> integer
#     The number of physical cores minus one, at least 1; 1 when the number of physical cores is
#     unknown (parallel::detectCores(logical = FALSE) gives NA).
#   rng_scheme_version  integer; raise by one when a change to the RNG scheme alters the draws
#
# Stored files (store$cached()): per scenario, its generated data (kind "generated", source
#   generate$name); per scenario x method, its result rows (kind "unit", source the method).
#   Keys (never parallel, n_cores or the experiment name, so experiments share stored files):
#     generated: list(scenario = the grid row as a list, seed_base, B, generator,
#       generator_version, data_schema, rng_scheme)
#     unit: list(scenario_key = store$hash_key(generated key), method, settings =
#       methods$resolve_settings(method, overrides), method_version, alpha, results_schema,
#       convergence_status, rng_scheme)
#   A scenario's data is read or generated only when one of its units has to be computed.
#   Only the main process calls the store: it looks up every unit (store$lookup()), sends the
#   scenarios with units to compute to the workers, and stores what they return with
#   store$cached() (the worker's run time as time_seconds).
#   Reused rows are returned unchanged, so a rerun gives the same result rows.
#
# Saving: store$save_run() writes the run folder and the summary under store$results_root().
#   Versions in the run key: list(methods = named list of each requested method's version and
#   resolved settings (only those, so registering a method changes no key), generator,
#   data_schema, results_schema, convergence_status, aggregation, rng_scheme). Raw
#   method_settings are excluded from the key because the resolved settings above represent
#   their effect canonically. The manifest's units table has one row per scenario x method:
#   scenario_id, method, method_version, status
#   ("success" when computed in this run, "skipped_existing" when reused), n_replicates,
#   n_failures (rows with status "failure"), time_seconds (in this run: the time the method
#   took when computed, without generating the data; the time to read the stored unit when
#   reused), scenario_key, unit_key and unit_path (relative to store$results_root()).
#
# RNG scheme (L'Ecuyer-CMRG):
#   - set.seed(seed_base) gives the base state. Scenario s owns one stream per stage:
#     generation (generate$generate_scenario()) and analysis (methods$run_method(), for methods
#     that draw random numbers). The main process derives a scenario's RNG states of both
#     stages and sends them with its task (generation states only when its data is generated),
#     so a worker draws exactly what the main process would.
#   - Replicate b uses substream b of its scenario's stream. Draws therefore do not depend on
#     B, on the order in which scenarios are processed or on serial vs parallel. Streams
#     follow scenario_id.
#
# Invariants:
#   - Parallel and serial runs give identical result rows, units (apart from time_seconds)
#     and run keys. Scenarios run in batches: plan (look up) in the main process, compute (in
#     this process in serial, on the cluster with parallel::parLapplyLB() in parallel), store.
#     A batch is 1 scenario in serial and 4 * n_cores scenarios in parallel. n_cores is capped
#     at the number of scenarios. An error while computing a scenario names its scenario_id.
#   - Workers start with --no-init-file, get the main process's .libPaths() and box.path, run
#     with SIM_STORE_READ_ONLY=true (the store's write guard) and load modules with box::use().
#     The cluster is stopped when the run ends, also after an error. Starting it costs a few
#     seconds, so smoke runs may be faster in serial.
#   - Progress messages (message()): the number of workers when parallel; per scenario when
#     its batch starts; plus the store's "store: computing ..."
#     message per stored file it computes; the last one holds the run key, the run folder and
#     the aggregation table.
#   - An interrupted run resumes: units stored before the interruption are reused (in serial
#     at most one scenario is lost, in parallel at most one batch).
#   - The caller's RNG state is unchanged afterwards.
# Errors:
#   - Stops on missing or unknown settings, naming them; on B, seed_base, alpha or smoke of the
#     wrong type; on parallel that is not TRUE or FALSE; on n_cores that is not a positive
#     whole number; on duplicate methods or methods that are not registered; on method_settings
#     for methods not requested.
#   - Stops when the grid fails scenarios$validate_grid().
#   - With parallel = TRUE, stops when the option box.path is not set (workers need it).
# Never:
#   - Changes the settings it is given. Writes outside store$results_root() and store$data_root().
#   - Reuses a stored unit after a change to a version, a resolved method setting or alpha
#     (each is in the unit key).
# Tests: tests/testthat/test-pipeline.R, tests/testthat/test-parallel.R,
#   tests/testthat/test-experiments.R
# ---------------------------------------------------------------------------------------------
# nolint end

#' @export
box::use(./run[run_experiment, run_versions])

#' @export
box::use(./rng[rng_scheme_version])

#' @export
box::use(./cluster[default_n_cores])
