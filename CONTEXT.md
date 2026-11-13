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

**Experiment**: one file `experiments/<name>.R` holding a `settings()` function and one guarded call
to `pipeline$run_experiment()`; it answers one question.
_Avoid_: study (the whole repo), script, simulation.

**Failure row**: the result row of a replicate whose `fit()` raised an error: `status =
"failure"`, `converged = FALSE`, `convergence_status = "error"`, the message in `error_message`.
_Avoid_: error row, failed fit.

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

**Slow test**: a test that runs only with `RUN_SLOW_TESTS=true`, such as a Monte Carlo check; it
starts with `skip_if_not_slow()`.
_Avoid_: long test, heavy test.

**Smoke run**: a run with `settings(smoke = TRUE)`: a tiny grid and B, to check that a change
works end to end.
_Avoid_: test run, quick run, dry run.

**Stream**: an L'Ecuyer-CMRG random-number stream; each scenario owns one per stage (generation,
analysis), and replicate b uses its substream b.
_Avoid_: seed (a seed is the single number `seed_base`).

**True effect**: the `effect` column of a scenario, the location shift of the treatment arm; the
target of bias, MSE and coverage.
_Avoid_: true value, parameter, delta.

<!-- Format:
**Term**: definition.
_Avoid_: synonym, synonym.
-->
