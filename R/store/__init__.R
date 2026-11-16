# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: store ------------------------------------------------------------------------------
# Purpose: stored files and their keys. For now: the run key, and saving and loading the run
#   record of one experiment run (run folder) and its summary (TEMPLATE_DESIGN.md Section 9).
#   Result units, generated data and the SQLite index come later.
#
# Exports:
#   results_root() -> path
#     The environment variable SIM_RESULTS_ROOT when set and not empty, otherwise
#     <repo root>/results. The repo root is found from this module's location, not from the
#     working directory.
#   run_key(settings, versions) -> string of 16 hex characters
#     xxhash64 (digest, serializeVersion = 3) of the canonicalised
#     list(settings = settings without parallel and n_cores, versions = versions).
#   save_run(settings, versions, units, results, aggregation)
#       -> list(experiment, run_key, run_dir, summary_csv, summary_json)
#     settings: an experiment's settings() (settings$name is the experiment; settings$smoke,
#     TRUE or absent/FALSE). versions: named list of the versions in the key (assembled by the
#     pipeline). units: data frame, one row per scenario x method. results: the result rows.
#     aggregation: the aggregation table. Writes the run folder and the summary (see Layout).
#   load_run(experiment, run_key) -> list(manifest, combined, aggregation)
#     The three files of a run folder as save_run() wrote them.
#   load_summary(experiment, run_key, smoke) -> data.frame
#     The summary CSV of a run (the aggregation table); smoke: TRUE for a smoke run's summary
#     (the _smoke suffix), FALSE for a full run's. String columns stay character, NA stays NA; a column that is
#     NA throughout is read as double (the CSV holds no types).
#
# Canonicalisation (run_key): recursive. Lists: NULL elements dropped, elements sorted by name
#   (radix order, so not locale-dependent). Data frames: a named list of columns, row names
#   dropped. Factors become character, integers double, -0 becomes 0, strings UTF-8; every other
#   attribute is dropped (names of atomic vectors are kept, unsorted). So B = 3L and B = 3, and
#   settings written in another order, give the same key. Functions and environments stop.
#
# Layout on disk (<root> = results_root()):
#   <root>/runs/<experiment>/<run key>/manifest.rds
#     list(run_key, experiment, smoke, settings, versions, units, created_at, git_commit)
#   <root>/runs/<experiment>/<run key>/combined.rds     list(results, grid = settings$grid)
#   <root>/runs/<experiment>/<run key>/aggregation.rds  the aggregation table
#   <root>/summaries/<experiment>/<run key>[_smoke].csv   the aggregation table (no row names)
#   <root>/summaries/<experiment>/<run key>[_smoke].json  experiment, run_key, smoke, settings
#     (grid as rows), versions, created_at, git_commit
#   created_at: ISO 8601 with offset (2026-11-13T14:05:00+01:00). git_commit: git rev-parse
#   HEAD in the repo root, NA (JSON null) when git is not available.
#
# Invariants:
#   - The same settings and versions always give the same key, across R sessions, R versions
#     and package versions (a pinned key in the tests guards this).
#   - Smoke and full runs, and different experiments, never write to the same place.
#   - Every write is atomic: a temporary file in the target folder, then file.rename(). Saving
#     the same run again overwrites its files. Folders are created as needed.
# Errors:
#   - save_run(), load_run() and load_summary() stop on an experiment name that is not letters,
#     digits, '_' and '-' only; load_run() and load_summary() stop on a run key that is not 16
#     hex characters; load_summary() stops on a smoke that is not TRUE or FALSE.
#   - load_run() stops for an unknown run, naming the experiment, the run key and the folder
#     looked in, and saying to run experiments/<experiment>.R first. load_summary() does the
#     same for a missing summary, naming the file looked for.
#   - run_key() stops on a value it cannot hash (a function or an environment).
#   - A write stops when renaming the temporary file fails; the temporary file is removed.
# Never:
#   - Writes outside results_root(). Includes parallel or n_cores in a key.
# Tests: tests/testthat/test-store.R
# ---------------------------------------------------------------------------------------------
# nolint end

#' @export
box::use(./paths[results_root])

#' @export
box::use(./key[run_key])

#' @export
box::use(./runs[save_run, load_run, load_summary])
