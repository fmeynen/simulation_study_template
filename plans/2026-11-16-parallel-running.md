# Plan: parallel running on a PSOCK cluster (issue #8)

Status: done when issue #8 closes.

With `parallel = TRUE` the pipeline computes the scenarios on a PSOCK cluster
(`parallel::parLapplyLB()`), which works on Windows (TEMPLATE_DESIGN.md Section 6). Workers
compute; only the main process writes stored files and the index.

## Decisions

- **Settings**: two new optional settings, `parallel` (TRUE/FALSE, absent means FALSE) and
  `n_cores` (a positive whole number; absent means `pipeline$default_n_cores()`). Neither is in
  a key (the store already drops them from the run key; the stored-file keys never had them).
- **`pipeline$default_n_cores()`**: `parallel::detectCores(logical = FALSE) - 1`, at least 1;
  1 when the number of physical cores is unknown (NA).
- **One code path for serial and parallel.** Per batch of scenarios the main process:
  1. *plans* each scenario: the unit keys, `store$lookup()` of each unit and, when a unit is
     missing, of the generated data. A scenario with a missing unit becomes a *task*: the grid
     row, `seed_base`, `B`, `alpha`, the methods to compute (name and overrides) and the path of
     the stored generated data (or none, then the task generates it).
  2. *computes* the tasks: `lapply()` in serial, `parLapplyLB()` on the cluster in parallel.
     A task returns the generated data (when it generated it), its time, and per method the
     result rows and their time. Workers look methods up by name in `methods$registry()`, so no
     module closures are serialised.
  3. *stores* the results with `store$cached()` (compute returns the worker's value; the
     worker's time is passed as `time_seconds`) and reads reused units.
  Batches: 1 scenario in serial (as before: an interruption loses at most one scenario);
  `4 * n_cores` scenarios in parallel (load balancing within a batch; an interruption loses at
  most one batch). n_cores is capped at the number of scenarios.
- **Store interface**:
  - new `lookup(kind, key, source) -> list(key, path, relative_path, reason)`, the reuse check
    of `cached()` without reading or computing; `reason` is NA when the file can be reused.
  - `cached()` gets `time_seconds = NULL`: when given, recorded in the index instead of the
    time `compute()` took (for values computed on a worker).
  - **Write guard**: with the environment variable `SIM_STORE_READ_ONLY=true`, every write
    (`cached()`, stored files, the index, `save_run()`) stops. The pipeline sets it on workers.
- **Workers** (`R/pipeline/cluster.R`): `makePSOCKcluster(n_cores, rscript_args =
  "--no-init-file")`; then the main process's `.libPaths()` and `box.path`, `SIM_STORE_READ_ONLY`,
  and `box::use(R/pipeline/worker)`. Stopped on exit, also after an error. Starting the
  cluster keeps the caller's RNG state.
- **Tests** (`tests/testthat/test-parallel.R`): parallel = serial (result rows and units
  without timings), also after a rerun that reuses stored units; the index has one row per
  stored file after a parallel run; `default_n_cores()`; the toy smoke experiment with
  `parallel = TRUE`. Write guard tests in `test-store.R`. That every worker has the guard is
  checked by `start_cluster()` itself (it stops otherwise), so every parallel run in the tests
  proves it; no test loads the internal cluster file (CLAUDE.md: modules only through exports).

## Work items

- [x] Store: `lookup()`, `time_seconds`, write guard + tests
- [x] Pipeline: settings, `default_n_cores()`, plan/compute/store per batch, cluster + tests
- [x] Docs: headers, `CONTEXT.md`, README, BACKLOG.md, TEMPLATE_DESIGN status
