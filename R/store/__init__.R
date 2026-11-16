# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: store ------------------------------------------------------------------------------
# Purpose: stored files and their keys: generated data and result units behind cached() and the
#   SQLite index, the run record of one experiment run (run folder) and its summary
#   (TEMPLATE_DESIGN.md Section 9), and their clean-up (list_files, prune).
#
# Exports:
#   results_root() -> path
#     The environment variable SIM_RESULTS_ROOT when set and not empty, otherwise
#     <repo root>/results. The repo root is found from this module's location, not from the
#     working directory.
#   data_root() -> path
#     SIM_DATA_ROOT when set and not empty, otherwise <repo root>/data. Generated data goes here.
#   hash_key(key) -> string of 16 hex characters
#     xxhash64 (digest, serializeVersion = 3) of the canonicalised key (a list; see below).
#   run_key(settings, versions) -> string of 16 hex characters
#     hash_key(list(settings = settings without parallel and n_cores, versions = versions)).
#   lookup(kind, key, source) -> list(key, path, relative_path, reason)
#     The reuse check of cached() alone: hashes the key and checks the index entry, the file and
#     its md5, without computing or reading. reason: NA when the file at path can be reused
#     (read it with readRDS(path)), else why cached() would compute (as below).
#   cached(kind, key, compute, source, source_version, schema_versions = list(),
#          time_seconds = NULL)
#       -> list(value, key, path, relative_path, status, reason)
#     kind: "generated" (one scenario's data) or "unit" (one scenario x method's result rows).
#     key: a named list holding everything the value depends on; hashed with hash_key().
#     compute: function() returning the value (any R object; data only). source: the generator
#     or method name (it names the folder). source_version: its integer version.
#     schema_versions: named list, recorded in the index. time_seconds: recorded in the index
#     instead of the run time of compute() when given (for a value computed elsewhere, such as
#     on a parallel worker). Returns the value, the key's hash,
#     the absolute path, the path relative to the root of its kind (as the index records it),
#     status "skipped_existing" (reused) or "computed", and reason: NA when
#     reused, else why it computed ("no index entry", "file missing", "md5 mismatch").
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
#   list_files() -> data.frame(path, kind, source, source_version, size_bytes, created_at, n_runs,
#                              runs)
#     One row per index row (stored file), sorted by path (relative to the root of its kind).
#     size_bytes: NA when the file is missing. runs: "<experiment>/<run key>" of every run that
#     refers to the file, sorted and joined by ", " ("" when none); n_runs: their number.
#   default_keep() -> character vector of run keys, sorted
#     The kept runs of prune() by default: the latest run of each experiment (largest manifest
#     created_at, compared as times; all runs tied at the latest are kept) and every run with a
#     full-run (non-smoke) summary CSV, the summaries git keeps.
#   prune(keep = default_keep(), dry_run = TRUE) -> list(files, total_bytes, dry_run)
#     keep: run keys of the kept runs (character(), possibly empty). files: the list_files()
#     rows of every stored file no kept run refers to; total_bytes: their summed size. Messages
#     the count and size. Only with dry_run = FALSE it deletes each such file's index row, then
#     the file. Run folders and summaries are never deleted: a pruned run still loads, and
#     rerunning it recomputes its units.
#
# Runs and references (list_files, default_keep, prune): a run is a run folder with a manifest.
#   It refers to the result units whose path is in its units table's unit_path and to the
#   generated data whose index key is in its scenario_key. Files on disk without an index row
#   are not listed (cached() never reuses them). Prune only while no experiment is running.
#
# Canonicalisation (hash_key, run_key, cached): recursive. Lists: NULL elements dropped,
#   elements sorted by name (radix order, so not locale-dependent). Data frames: a named list of
#   columns, row names dropped. Factors become character, integers double, -0 becomes 0, strings
#   UTF-8; every other attribute is dropped (names of atomic vectors are kept, unsorted). So
#   B = 3L and B = 3, and settings written in another order, give the same key. Functions and
#   environments stop.
#
# cached(): reuses the stored file only when its index entry exists, the file exists and its md5
#   matches the index. Otherwise it messages "store: computing <kind> <path> (<reason>)", calls
#   compute(), writes the file atomically and then inserts or replaces its index row. The
#   index cannot be rebuilt from the files (they hold only data): back up the results root and
#   the data root together, and keep them on a local disk (SQLite locks are unreliable on
#   OneDrive and network drives).
#
# Layout on disk (<root> = results_root(), <data> = data_root()):
#   <data>/generated/<generator>/<key>.rds   generated data of one scenario (all replicates)
#   <root>/units/<method>/<key>.rds          result rows of one scenario x method
#   <root>/index.sqlite   table files, one row per stored file: path (relative to <data> or
#     <root>: generated/<generator>/<key>.rds, units/<method>/<key>.rds; the primary key),
#     kind, key, md5, source, source_version, schema_versions (JSON), created_at, git_commit,
#     time_seconds (run time of compute()).
#   <root>/runs/<experiment>/<run key>/manifest.rds
#     list(run_key, experiment, smoke, settings, versions, units, created_at, git_commit)
#   <root>/runs/<experiment>/<run key>/combined.rds     list(results, grid = settings$grid)
#   <root>/runs/<experiment>/<run key>/aggregation.rds  the aggregation table
#   <root>/summaries/<experiment>/<run key>[_smoke].csv   the aggregation table (no row names)
#   <root>/summaries/<experiment>/<run key>[_smoke].json  experiment, run_key, smoke, settings
#     (grid as rows), versions, created_at, git_commit
#   created_at: ISO 8601 with offset (2026-11-13T14:05:00+01:00). git_commit: git rev-parse
#   HEAD in the repo root (looked up at most once a minute), NA (JSON null) when git is not
#   available.
#
# Invariants:
#   - The same settings and versions always give the same key, across R sessions, R versions
#     and package versions (a pinned key in the tests guards this).
#   - Smoke and full runs, and different experiments, never write to the same run folder or
#     summary. Stored files are shared by every run whose key matches.
#   - Every write is atomic: a temporary file in the target folder, then file.rename(), which
#     replaces an existing target (also on Windows). Writing the same file again overwrites
#     it. Folders are created as needed.
#   - An index row is written only after its file; writes run in a transaction, and a second
#     R session waits up to 10 s for the lock. Only the main R process calls cached().
#   - Write guard: when the environment variable SIM_STORE_READ_ONLY is "true" (the pipeline
#     sets it on parallel workers), cached(), save_run() and every write to a stored file or
#     the index stop before writing anything.
# Errors:
#   - save_run(), load_run() and load_summary() stop on an experiment name that is not letters,
#     digits, '_' and '-' only; load_run() and load_summary() stop on a run key that is not 16
#     hex characters; load_summary() stops on a smoke that is not TRUE or FALSE.
#   - load_run() stops for an unknown run, naming the experiment, the run key and the folder
#     looked in, and saying to run experiments/<experiment>.R first. load_summary() does the
#     same for a missing summary, naming the file looked for.
#   - run_key() stops on a value it cannot hash (a function or an environment).
#   - hash_key(), run_key() and cached() stop on a value they cannot hash (a function or an
#     environment).
#   - cached(), save_run() and prune(dry_run = FALSE) stop when SIM_STORE_READ_ONLY is "true",
#     naming it.
#   - prune() stops, deleting nothing, on a keep that is not a character vector of run keys, on a
#     run key in keep without a run folder (naming it), and on a dry_run that is not TRUE or FALSE.
#   - lookup() and cached() stop on an unknown kind and on a source that is not letters,
#     digits, '_' and '-' only; cached() also on a source_version that is not a whole number.
#     An error in compute() is passed on; nothing is written.
#   - A write stops when renaming the temporary file fails; the temporary file is removed.
# Never:
#   - Writes outside results_root() and data_root(). Includes parallel or n_cores in a key.
#   - Reuses a stored file the index does not vouch for.
# Tests: tests/testthat/test-store.R, tests/testthat/test-store-prune.R
# ---------------------------------------------------------------------------------------------
# nolint end

#' @export
box::use(./paths[results_root, data_root])

#' @export
box::use(./key[hash_key, run_key])

#' @export
box::use(./cached[cached, lookup])

#' @export
box::use(./runs[save_run, load_run, load_summary])

#' @export
box::use(./prune[list_files, default_keep, prune])
