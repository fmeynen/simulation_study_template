# Plan: stored stages and the SQLite index (issue #7)

Status: done when issue #7 closes.

Generated data (one file per scenario) and result units (one file per scenario x method) go
through `store$cached()`, backed by one SQLite index. Reruns reuse every unit whose key is
unchanged; an interrupted run resumes (TEMPLATE_DESIGN.md Section 9).

## Decisions

- **Store interface** (new exports):
  - `cached(kind, key, compute, source, source_version, schema_versions = list())`
      `-> list(value, key, path, relative_path, status, reason)`. `kind` is `"generated"` or `"unit"`; `key` a
    named list (hashed like the run key); `source` the generator or method name (it names the
    folder); `status` `"computed"` or `"skipped_existing"`; `reason` `NA` or why it computed:
    `"no index entry"`, `"file missing"`, `"md5 mismatch"`.
  - `hash_key(key)`: the 16-hex hash of a canonicalised list; `run_key()` uses it. The pipeline
    needs it to put the scenario key into the unit key without loading the data.
  - `data_root()`: `SIM_DATA_ROOT` when set and not empty, otherwise `<repo root>/data`.
- **Layout**: `<data root>/generated/<generator>/<key>.rds` and
  `<results root>/units/<method>/<key>.rds`; the index is `<results root>/index.sqlite`. The
  index stores paths relative to the kind's root (`generated/toy/<key>.rds`,
  `units/welch_t/<key>.rds`), so moving the repo keeps it valid.
- **Index**: table `files`, primary key `path` (it holds the kind folder, source and key): `kind`, `key`, `md5`, `source`,
  `source_version`, `schema_versions` (JSON), `created_at`, `git_commit`, `time_seconds`
  (the run time of `compute()`). Writes are `INSERT OR REPLACE` inside a transaction;
  `busy_timeout` 10 s so two sessions wait instead of failing.
- **Reuse**: only when the entry exists, the file exists and `tools::md5sum()` matches. Else a
  message `store: computing <kind> <path> (<reason>)`, then `compute()`, an atomic write, then the
  index row. An error in `compute()` writes nothing.
- **Keys** (built by the pipeline):
  - generated: `list(scenario = <grid row as a list>, seed_base, B, generator, generator_version,
    data_schema, rng_scheme)`;
  - unit: `list(scenario_key = <hash of the generated key>, method, settings = <resolved
    settings>, method_version, alpha, results_schema, convergence_status, rng_scheme)`.
  - Neither holds `parallel`, `n_cores` or the experiment name, so experiments share files.
- **New exports elsewhere**: `generate$name` (`"toy"`, the generator folder) and
  `methods$resolve_settings(method, settings)` (defaults merged with overrides, the same checks
  as `run_method()`).
- **Pipeline**: the generated data of a scenario is loaded only when one of its units must be
  computed. The units table of the manifest gets `scenario_key`, `unit_key` and `unit_path`
  (relative); `status` is `"success"` (computed) or `"skipped_existing"` (reused). Result rows
  are not changed on reuse, so a rerun gives identical rows.
- **Golden run**: runs in a temporary results root and data root, so a stale stored unit can
  never hide a missing version bump.
- **Tests**: interface tests of `cached()` in `test-store.R`; reuse, version bump, deletion,
  corruption, resume (an interrupted run, simulated by stopping from a progress message) and
  sharing between experiments in `test-pipeline.R`. `local_results_root()` also sets
  `SIM_DATA_ROOT`.
- **`file.rename()` on Windows**: already verified (BACKLOG.md); a store test overwrites an
  existing unit file to keep it checked.

## Work items

- [x] Store: `hash_key()`, `data_root()`, `cached()` with the index + tests
- [x] `generate$name`, `methods$resolve_settings()` + tests
- [x] Pipeline uses `cached()`; manifest units columns; golden run in a temporary root + tests
- [x] Docs: headers, `CONTEXT.md`, README, BACKLOG.md, design status, `dependencies.R`
