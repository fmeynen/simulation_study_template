# Plan: tracer bullet (issue #3)

Status: done when issue #3 closes.

`toy_two_arm` runs end to end in serial with one method, `welch_t`, all in memory. Each module the
pipeline needs gets its minimal form behind its interface header. The store and report modules
stay empty (issues #6, #7, #9).

## Decisions

- **scenarios**: the grid columns of the toy study (`n`, `effect`, `distribution`) and a table
  of renamed values are defined in `R/scenarios/columns.R`. `build_grid()` validates its output;
  `bind_grids()` renumbers `scenario_id` as `1..k` across the bound grids, so the ids of earlier
  grids stay the same. `validate_grid()` also rejects unknown columns (typos such as `efect`).
- **generate**: `generate_scenario(scenario, B, rng_states)` takes one L'Ecuyer-CMRG
  `.Random.seed` state per replicate and restores the caller's RNG state afterwards. Columns:
  `scenario_id`, `replicate`, `arm` (`"control"`, `"treatment"`), `y`. Lognormal arms are
  `exp(N(0, 1))`, with `effect` added to the treatment arm.
- **methods**: `run_method(method, data, settings, alpha)` takes a method name (or a method spec, for tests), the data of one
  scenario (all replicates) and the overrides; it returns one row per replicate. Alpha reaches
  `fit()` as `settings$alpha`; a method's defaults and overrides may not set it. Unknown setting
  names and unknown fit outputs stop with a message. The result columns are exported once as
  `result_columns` (name -> type). The failure row and the convergence-status precedence come in
  issue #4; here every row has `status = "success"`.
- **The alpha column is called `alpha`**, not `interaction_alpha` as the design had (now updated): the toy study
  has no interaction.
- **pipeline**: `run_experiment(settings)` checks the settings names, validates the grid,
  generates and analyses per scenario in row order, aggregates and returns
  `invisible(list(results, aggregation))`. It reports progress with `message()`, ending with the
  aggregation table. Streams: `set.seed(seed_base)` with L'Ecuyer-CMRG, then
  `nextRNGStream()` `2 * (scenario_id - 1) + stage` times (stage 1 = generation, 2 = analysis),
  then `nextRNGSubStream()` `b - 1` times for replicate `b`.
- **aggregate**: one row per scenario x method with the scenario columns, `n_replicates`, `bias`,
  `mse`, `coverage`, `type_i_error` (`NA` unless `effect == 0`) and `power` (`NA` when
  `effect == 0`). Failure rows and rows without a value don't count.

## Tests

`test-scenarios.R`, `test-generate.R`, `test-method-contract.R`, `test-aggregate.R`,
`test-pipeline.R` (RNG independence of B and of scenario order) and `test-experiments.R`
(running the experiment as a script with smoke settings; sourcing it does not run it).

Not in this bullet: the golden test `test-golden-toy_two_arm.R` (CLAUDE.md section 5) comes with
the golden workflow in issue #5.
