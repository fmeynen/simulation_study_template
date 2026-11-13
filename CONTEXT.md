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

**Golden fixture**: `tests/testthat/fixtures/golden_<experiment>.rds`, the result rows of an
experiment's golden run (no timings, timestamps or paths) and the method and shared versions; made
only by `make_golden()`, checked by `compare_golden()`.
_Avoid_: snapshot, reference output.

**Golden run**: an experiment run with its full `settings()` cut to the first two scenarios and
`B = 2`, the run a golden fixture stores.
_Avoid_: golden output, mini run.

**Bump needed**: the failure of `compare_golden()` when a method's golden rows changed while its
`version` and every shared version stayed the same; the fix is a version bump, never a new fixture.
_Avoid_: version mismatch, stale version.

**Method spec**: the list a method exports (`name`, `version`, `defaults`, `fit`, and optionally
`applies`); `registry()` lists every method spec by name.
_Avoid_: method object, method definition.

**Replicate**: one simulated data set of a scenario, numbered `b = 1..B`.
_Avoid_: repetition, iteration, simulation run.

**Result row**: the output of a method on one replicate, with the fixed result columns
(`methods$result_columns`).
_Avoid_: result record, fit result.

**Scenario**: one row of the scenario grid: one combination of parameter values (`n`, `effect`,
`distribution` in the toy study), identified by `scenario_id`.
_Avoid_: setting, condition, cell.

**Scenario grid**: the data frame of all scenarios of an experiment, built with
`scenarios$build_grid()` and `scenarios$bind_grids()`.
_Avoid_: design matrix, parameter table.

**Settings**: the list an experiment's `settings()` returns; `method_settings` are the overrides
of a method's `defaults`.
_Avoid_: config, parameters, options.

**Shared versions**: the versions that cover every method's rows: `generate$version`,
`generate$data_schema_version`, `methods$results_schema_version` and
`methods$convergence_status_version`. A bumped shared version explains changed golden rows.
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
