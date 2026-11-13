# Plan: runs and summaries on disk (issue #6)

Status: done when issue #6 closes.

`run_experiment()` writes each run to its own run folder and a summary (CSV + JSON), and returns a
handle. `store$load_run()` reads a run back. Result units, generated data and the SQLite index
are later issues; this one writes only the run record and the summary (TEMPLATE_DESIGN.md
Section 9, "Runs and summaries").

## Decisions

- **Store interface** (`R/store/`):
  - `results_root()`: the environment variable `SIM_RESULTS_ROOT` when set and not empty,
    otherwise `<repo root>/results`. An environment variable (not an option) so a test can
    redirect experiment scripts it runs in a fresh `Rscript` too.
  - `run_key(settings, versions)`: xxhash64 (`digest`, `serializeVersion = 3`) of the
    canonicalised `list(settings = settings without parallel and n_cores, versions = versions)`.
  - `save_run(settings, versions, units, results, aggregation)`: writes the run folder and the
    summary, returns the handle.
  - `load_run(experiment, run_key)`: returns `list(manifest, combined, aggregation)`; stops naming
    the experiment, the run key and the folder looked in, and says to run the experiment first.
- **Canonicalisation**: recursive. Lists: drop `NULL` elements, sort by name. Data frames (the
  grid): a named list of columns, row names dropped. Factors become character, integers become
  double, `-0` becomes `0`, strings become UTF-8, every other attribute is dropped. So `B = 3L`
  and `B = 3` give the same key. A pinned key value in the tests guards against changes across R
  versions.
- **Versions in the key** (assembled by the pipeline): the `version` of each requested method,
  the generator `version`, `data_schema_version`, `results_schema_version`,
  `convergence_status_version`, `aggregation_version` and a new pipeline
  `rng_scheme_version` (1). The aggregation settings (`alpha`) are part of the settings. Only the
  requested methods count, so registering a new method changes no existing key.
- **Smoke flag**: `settings()` gets an optional setting `smoke` (`TRUE`/`FALSE`; absent means
  `FALSE` for the suffix). It is part of the key, and the summary of a smoke run gets the
  `_smoke` suffix. An absent `smoke` and `smoke = FALSE` give different keys (the store drops
  only `NULL` settings); experiments always set it, so this does not matter in practice.
- **Run folder** `<root>/runs/<experiment>/<run key>/`:
  - `manifest.rds`: `list(run_key, experiment, smoke, settings, versions, units, created_at,
    git_commit)`; `units` has one row per scenario x method: `scenario_id`, `method`,
    `method_version`, `status` (`"success"` for now), `n_replicates`, `n_failures`,
    `time_seconds`.
  - `combined.rds`: `list(results, grid)`.
  - `aggregation.rds`: the aggregation table.
- **Summary** `<root>/summaries/<experiment>/<run key>[_smoke].csv` (the aggregation table) and
  `.json` (experiment, run key, smoke, settings, versions, creation time, git commit).
- **Atomic writes**: write to a temporary file in the target folder, then `file.rename()`. A
  rerun with the same key overwrites the files.
- **Handle**: `run_experiment()` returns, invisibly, `list(experiment, run_key, run_dir,
  summary_csv, summary_json, results, aggregation)`. It keeps `results` and `aggregation`, so
  callers don't need to read them back from disk.
- **git commit**: `git rev-parse HEAD` in the repo root; `NA` when git is unavailable.
- `parallel` and `n_cores` are not settings yet (issue #8 adds them). `run_key()` drops them
  already, and the key tests check that.

## Work items

- [x] Store module `R/store/` + `tests/testthat/test-store.R`
- [x] Pipeline writes the run (`R/pipeline/`), experiment `smoke` setting, pipeline and experiment
      tests, docs (headers, `CONTEXT.md`, `BACKLOG.md`, `dependencies.R`)
- [x] Full run of `toy_two_arm`; commit its summary
