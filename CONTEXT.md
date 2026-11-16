# Glossary

Domain terms used in code, reports and plans. Each term has a definition and an _Avoid_ line with
synonyms not to use. Add a term here when you introduce one.

**Aggregation table**: the output of `aggregate$aggregate_results()`: one row of performance
metrics (bias, MSE, coverage, type I error, power) per scenario x method.
_Avoid_: summary table, results table.

**Applicability gate**: a method's optional `applies(data, settings)`, with its threshold as a
setting (e.g. `max_n`); when closed, the replicate gets `status = "skipped_by_config"` and
`convergence_status = "skipped"`, not a failure.
_Avoid_: filter, guard, skip rule.

**Convergence status**: the one `convergence_status` of a result row: `error` > `not_converged` >
`converged_singular` > `converged_warning` > `converged_ok` for a row that ran, `skipped` for a row
a gate skipped. Converged means the method met its own stopping rule.
_Avoid_: fit status, convergence flag.

**Convergence shares**: the `prop_<status>` columns of the aggregation table, one per convergence
status; per scenario x method they sum to 1.
_Avoid_: convergence rates, convergence proportions.

**Error boundary**: the one `tryCatch()` per replicate in `run_method()` around the gate and
`fit()`; an error inside it gives a failure row and the other replicates carry on.
_Avoid_: error handler, try block.

**Experiment**: one file `experiments/<name>.R` holding a `settings()` function and one guarded call
to `pipeline$run_experiment()`; it answers one question.
_Avoid_: study (the whole repo), script, simulation.

**Failure row**: the result row of a replicate whose gate or `fit()` raised an error: `status =
"failure"`, `converged = FALSE`, `convergence_status = "error"`, the message in `error_message`.
_Avoid_: error row, failed fit.

**Manifest**: `manifest.rds` in a run folder: the run key, experiment, smoke flag, settings,
versions, the units table (one row per scenario x method, with its method version, status
`success` or `skipped_existing`, replicate and failure counts, run time, scenario key, unit key
and unit path), creation time and git commit.
_Avoid_: metadata, run info, log.

**Data root**: the folder generated data goes under: `SIM_DATA_ROOT` when set and not empty,
otherwise `data/` in the repo root (`store$data_root()`).
_Avoid_: data dir, cache folder.

**Generated data**: the stored data of one scenario, all B replicates in long format, at
`<data root>/generated/<generator>/<scenario key>.rds`; shared by every run with the same key.
_Avoid_: simulated data set, cache, data file.

**Index**: `<results root>/index.sqlite`, one row per stored file (path, kind, key, md5, source
and its version, schema versions, creation time, git commit, run time). It cannot be rebuilt from
the files.
_Avoid_: database, catalogue, registry (the registry lists methods).

**Kept run**: a run `store$prune()` keeps the stored files of: by default (`store$default_keep()`)
the latest run of each experiment and every run with a full-run summary. A run refers to stored
files through its manifest's units table (unit paths and scenario keys).
_Avoid_: protected run, pinned run.

**Prune**: `store$prune(keep, dry_run = TRUE)`: list, and with `dry_run = FALSE` delete, every
stored file (and its index row) no kept run refers to. Run folders and summaries stay.
_Avoid_: clean, purge, garbage collection.

**Result unit**: the stored result rows of one scenario x method (all replicates), at
`<results root>/units/<method>/<unit key>.rds`; shared by every run and experiment with the same
key.
_Avoid_: cache entry, chunk, result file.

**Scenario key**: the hash of everything a scenario's generated data depends on: its grid row
(with `scenario_id`), `seed_base`, B, the generator and its version, the data schema and RNG
scheme versions.
_Avoid_: scenario hash, data key.

**Stored file**: a file `store$cached()` writes and reuses: generated data or a result unit. It
is reused only when its index entry exists, the file exists and its md5 matches.
_Avoid_: cached file, artifact.

**Unit key**: the hash of everything a result unit depends on: the scenario key, the method and
its resolved settings and version, alpha, and the results, convergence-status and RNG scheme
versions. Never `parallel`, `n_cores` or the experiment name.
_Avoid_: unit hash, method key.

**Worker**: an R process of the PSOCK cluster of a parallel run (`parallel = TRUE`). It computes
the generated data and result rows of the scenarios it is sent and returns them; it never writes
to the store (write guard).
_Avoid_: node, child, slave.

**Task**: the work a worker (or, in serial, the main process) does for one scenario:
generate its data or read the stored data, then run the methods whose units are not stored yet.
`plan_scenario()` makes it, `compute_task()` does it, the main process stores what it returns.
Tasks run in batches (1 scenario in serial, `4 * n_cores` in parallel).
_Avoid_: job, chunk.

**Write guard**: the store's refusal to write when `SIM_STORE_READ_ONLY` is `"true"`, as it is on
every worker, so only the main process writes stored files, run folders, summaries and the index.
_Avoid_: lock, read-only mode.

**Golden fixture**: `tests/testthat/fixtures/golden_<experiment>.rds`, the result rows of an
experiment's golden run (no timings, timestamps or paths) and the method and shared versions; made
only by `make_golden()`, checked by `compare_golden()`.
_Avoid_: snapshot, reference output.

**Golden run**: an experiment run with its full `settings()` cut to the first two scenarios,
`B = 2` and `parallel = FALSE`, the run a golden fixture stores.
_Avoid_: golden output, mini run.

**Bump needed**: the failure of `compare_golden()` when a method's golden rows changed while its
`version` and every shared version stayed the same; the fix is a version bump, never a new fixture.
_Avoid_: version mismatch, stale version.

**Method spec**: the list a method exports (`name`, `version`, `defaults`, `fit`, and optionally
`applies`); `registry()` lists every method spec by name.
_Avoid_: method object, method definition.

**Replicate**: one simulated data set of a scenario, numbered `b = 1..B`.
_Avoid_: repetition, iteration, simulation run.

**Metric column**: a numeric column after `method` in the aggregation table (bias, power,
`prop_converged_ok`, ...); the report helpers tabulate and plot one at a time.
_Avoid_: measure, statistic, outcome.

**Report**: a Quarto document under `reports/` that loads stored results through
`report$load_results()` (the summary, or the replicate rows of a local run folder) and shows them
with the `report` module's `table_*()` and `plot_*()` helpers; it never computes results.
_Avoid_: analysis script, notebook.

**Result row**: the output of a method on one replicate, with the fixed result columns
(`methods$result_columns`).
_Avoid_: result record, fit result.

**Results root**: the folder result units, the index, run folders and summaries go under:
`SIM_RESULTS_ROOT` when set and not empty, otherwise `results/` in the repo root
(`store$results_root()`). Tests point it, and the data root, at a temporary folder.
_Avoid_: output folder, results dir.

**Run**: one call of `pipeline$run_experiment(settings)`: it computes or reuses the result units
of every scenario x method, aggregates them and saves a run folder and a summary under its run
key. Rerunning the same settings with the same versions is the same run.
_Avoid_: job, execution, simulation run.

**Run folder**: `<results root>/runs/<experiment>/<run key>/`, holding the manifest,
`combined.rds` (result rows and grid) and `aggregation.rds` of one run; local only.
_Avoid_: run directory, run cache.

**Run key**: the 16 hex characters that name a run: a hash of the settings (without `parallel`
and `n_cores`) and the versions (requested methods, generator, schemas, aggregation, RNG
scheme), from `store$run_key()`. The same settings and versions always give the same key.
_Avoid_: run id, hash, cache key.

**Scenario**: one row of the scenario grid: one combination of parameter values (`n`, `effect`,
`distribution` in the toy study), identified by `scenario_id`.
_Avoid_: setting, condition, cell.

**Scenario columns**: `scenario_id` and the scenario parameters (`n`, `effect`, `distribution` in
the toy study), the first columns of the scenario grid and of the aggregation table.
_Avoid_: key columns, design columns.

**Scenario grid**: the data frame of all scenarios of an experiment, built with
`scenarios$build_grid()` and `scenarios$bind_grids()`.
_Avoid_: design matrix, parameter table.

**Settings**: the list an experiment's `settings()` returns; `method_settings` are the overrides
of a method's `defaults`.
_Avoid_: config, parameters, options.

**Shared versions**: the versions that cover every method's rows: `generate$version`,
`generate$data_schema_version`, `pipeline$rng_scheme_version`, `methods$results_schema_version`
and `methods$convergence_status_version`. A bumped shared version explains changed golden rows.
_Avoid_: global version, schema number.

**Slow test**: a test that runs only with `RUN_SLOW_TESTS=true`, such as a Monte Carlo check; it
starts with `skip_if_not_slow()`.
_Avoid_: long test, heavy test.

**Smoke run**: a run with `settings(smoke = TRUE)`: a tiny grid and B, to check that a change
works end to end.
_Avoid_: test run, quick run, dry run.

**Stopping rule**: the condition under which a method counts its fit as converged; each method
states it in its header (closed-form methods always converge).
_Avoid_: convergence criterion, termination rule.

**Stream**: an L'Ecuyer-CMRG random-number stream; each scenario owns one per stage (generation,
analysis), and replicate b uses its substream b.
_Avoid_: seed (a seed is the single number `seed_base`).

**RNG state**: one `.Random.seed` vector: the start of a replicate's substream of one stage's
stream. `generate_scenario()` and `run_method()` take a list of them (`rng_states`), and
replicate b runs with `rng_states[[b]]`; the main process derives them (generation and analysis
states) and sends them with the task.
_Avoid_: seed (a seed is the single number `seed_base`).

**Study under test**: the study-specific values the generic tests use, all in
`tests/testthat/helper-study.R`: the main experiment's name, a small scenario grid, the methods to
run and a method-settings override. A new study changes that file, not the generic tests.
_Avoid_: test study, toy fixture.

**Summary**: the CSV (the aggregation table) and JSON (settings, versions, run key, creation time,
git commit) of a run under `<results root>/summaries/<experiment>/`, named by the run key; a smoke
run's get the `_smoke` suffix. Full-run summaries are the only results committed to git.
_Avoid_: report, results file, output.

**Test decision**: the `reject` column of a result row (`p_value < alpha`); only rows with one
count towards type I error and power.
_Avoid_: test result, significance.

**True effect**: the `effect` column of a scenario, the location shift of the treatment arm; the
target of bias, MSE and coverage.
_Avoid_: true value, parameter, delta.

<!-- Format:
**Term**: definition.
_Avoid_: synonym, synonym.
-->
