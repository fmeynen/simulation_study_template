# Simulation study template: design

Status: built (2026-11-16). The seven modules, the toy study, its draft report, the golden
workflow and the tests follow this design; the module headers are the current interfaces.

This document describes the GitHub template repository `simulation_study_template` for future R
simulation studies. It draws on two existing repositories and on the idea of *deep modules*:

- `2026_Janssen_CellProportionEstimation`: several experiments, layers split by kind of operation
  (`simulation`, `calculation`, `extraction`, `orchestration`, …), a hash-keyed `.rds` cache plus
  committed CSV + JSON results for reports.
- `2026_RealiseD`: one pipeline split by stage (generation → analysis → aggregation), a method
  registry, a staged artifact store with manifests and schema versions, renv, a golden-output test.
- [How to make codebases AI agents love](https://www.aihero.dev/how-to-make-codebases-ai-agents-love):
  an agent arrives with no memory of the codebase each time, so the codebase must be easy to find
  your way around: a few deep modules, each with its own folder and a small interface, tests as
  the feedback loop.

---

## 1. Goals

1. **A working study on day one.** A new repo runs a small toy study end to end in seconds. You
   replace the toy parts with the real model and methods.
2. **About seven chunks.** The code is a fixed set of modules that matches how you think about a
   simulation study. Each module hides most of its code behind a small interface.
3. **Agents read interfaces, not implementations.** An agent can learn what a module does from one
   header and its exports, and can check its work with tests that go through that interface.
4. **Reproducible by construction.** Pinned packages, an RNG scheme where results do not depend on
   B, the number of cores or the run order, and results that record what produced them.
5. **No dead code.** Nothing deprecated stays in the working tree for an agent to read or copy.

## 2. Principles

Terms follow the codebase-design vocabulary: a **module** has one **interface** (everything a
caller must know: signatures, invariants, error modes, cost), sitting at a **seam**. A module is
**deep** when a lot of behaviour sits behind a small interface.

- **The interface is the test surface.** Callers and tests cross the same seam. Testing a
  function no one else calls is a sign the module has the wrong shape (exception: statistical
  oracle tests, [Section 8](#8-tests)).
- **Group modules by topic, not by kind of operation.** Janssen's split into `simulation`,
  `calculation` and `extraction` led to calls going both ways between layers. The template groups
  code by pipeline stage, and the `methods/` module holds the domain code.
- **A seam needs at least two adapters.** `methods/` is a real seam (several methods behind one
  contract). Don't add other plug-in points until two implementations need them.
- **Hidden means hidden.** Internals are not exported, so they don't exist for callers. This is
  enforced by `box`, not by convention.
- **Settings are data owned by the experiment; behaviour is owned by modules.** Experiment files
  hold no logic beyond building settings and making one call.

## 3. Repository layout

```
simulation_study_template/
├── README.md                 For humans: what the study is, how to run it, where results are
├── CLAUDE.md                 For agents: rules, commands, conventions (Section 10)
├── CONTEXT.md                Glossary of domain terms, with _Avoid_ lines
├── NEW_PROJECT.md            Checklist for turning the template into a project (Section 13)
├── BACKLOG.md                Open issues and ideas
├── <project>.Rproj
├── .Rprofile                 Activates renv; sets box.path to the repo root
├── renv.lock, renv/          Pinned packages
├── dependencies.R            Packages renv's scan cannot see (testthat, styler, …)
├── .renvignore               Excludes reference/, results/, data/, documents
├── .lintr                    lintr configuration (Section 11)
├── .gitignore
├── R/                        All study code, as box modules (Section 4)
│   ├── scenarios/
│   ├── generate/
│   ├── methods/
│   │   ├── __init__.R        The method contract, registry and run_method()
│   │   ├── welch_t/
│   │   ├── wilcoxon/
│   │   ├── iterative_fit/
│   │   └── permutation/
│   ├── pipeline/
│   ├── aggregate/
│   ├── store/
│   └── report/
├── experiments/              One file per experiment (Section 7)
│   └── toy_two_arm.R
├── tests/
│   ├── testthat.R
│   └── testthat/
│       ├── helper-*.R
│       ├── test-<module>.R               Interface tests per module
│       ├── test-method-contract.R        Every registered method satisfies the contract
│       ├── test-golden-<experiment>.R    One golden test per experiment
│       ├── test-lint.R
│       └── fixtures/                     Golden fixtures, compare_golden(), make_golden()
├── reports/
│   ├── drafts/               Quarto; read stored results only
│   └── final/
├── meeting_notes/            Quarto update slides, YYMMDD in the name
├── plans/                    Agreed plans, YYYY-MM-DD-topic.md
├── reference/                External code you reimplement, never sourced (Section 12)
│   └── <source>/
│       ├── (original files, unchanged)
│       └── DIFFERENCES.md
├── supplementary_material/
│   ├── papers/               All literature (domain and statistical)
│   ├── R_package_manuals/
│   └── derivations/          Your own notes and derivations (.tex/.qmd + .pdf)
├── data/                     Gitignored except .gitkeep files
│   ├── generated/<generator>/<scenario key>.rds   Stored generated data (Section 9)
│   ├── raw/, processed/      Only if a study also uses real data
│   └── test/                 Small fixed inputs for tests
└── results/                  Gitignored except summaries/
    ├── index.sqlite          Store-wide index of every stored file
    ├── units/<method>/<unit key>.rds              Result units: scenario x method
    ├── runs/<experiment>/<run key>/               manifest.rds, combined.rds, aggregation.rds
    ├── summaries/<experiment>/<run key>.csv/.json Committed: full runs only
    └── figures/              Figures written by reports or figure functions
```

Changes compared with the current repos: `research_question/` is gone (`meeting_notes/` moves up
a level, research papers go to `supplementary_material/papers/`); there are no `deprecated/`
folders; `scripts/` becomes `R/` (modules) plus `experiments/` (entry points).

## 4. Modules

Every folder under `R/` is a [box](https://klmr.me/box/) module. Only functions marked
`#' @export` in its `__init__.R` are visible to callers; everything else is internal.

| Module | Interface (first draft) | Hides |
|---|---|---|
| `scenarios` | `build_grid(...)`, `bind_grids(...)`, `validate_grid(grid)` | Cartesian expansion, type checks, `scenario_id` numbering, rejection of renamed values with a helpful message |
| `generate` | `generate_scenario(scenario, B, rng_states)` → long data frame with a fixed column set; `name`, `version`, `data_schema_version` | The data-generating model, dropout/missingness, transformations |
| `methods` | `registry()`, `run_method(method, data, settings, alpha, rng_states)` → result rows; `resolve_settings(method, settings)` | Each method's preparation, fit, extraction, convergence rules; one error boundary per replicate |
| `pipeline` | `run_experiment(settings)` → handle to the stored results; `default_n_cores()` | Stage order, RNG streams, `map_tasks()`, progress messages, calling `store` |
| `aggregate` | `aggregate_results(results, scenarios, alpha)` → one row per scenario × method | Performance metrics (bias, MSE, coverage, type I error, power, convergence shares, run time) and their eligibility rules |
| `store` | `cached(kind, key, compute, source, source_version, schema_versions, time_seconds)`, `lookup(kind, key, source)`, `hash_key(key)`, `results_root()`, `data_root()`, `save_run(...)`, `load_run(experiment, run_key)`, `load_summary(experiment, run_key, smoke)`, `prune(keep, dry_run = TRUE)`, `default_keep()`, `list_files()` | Paths, key hashing, the SQLite index, md5 checks, atomic writes (Section 9) |
| `report` | `load_results(experiment, settings, level = "summary")`, `table_*()`, `plot_*()` | Finding the run for `settings`, reading summaries or run folders, formatting, ggplot themes |

Callers use them as `box::use(R/pipeline, R/scenarios)` and then `pipeline$run_experiment(...)`.
`.Rprofile` sets `options(box.path = <repo root>)` so the same `box::use()` lines work from
`experiments/`, `tests/` and `reports/`. Check that this works with renv, Quarto and PSOCK workers
when the template is built.

### Interface header

Every `__init__.R` starts with a header like the one below, before any code. It is the one file an
agent reads to use the module.

```r
# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: aggregate ----------------------------------------------------------------------------
# Purpose: turns per-replicate result rows into one row of performance metrics per
#   scenario x method.
#
# Exports:
#   aggregate_results(results, scenarios, alpha) -> data.frame
#
# Invariants:
#   - Convergence shares (prop_error, prop_not_converged, ..., prop_converged_ok) sum to 1.
#   - Type I error is computed only when the true effect is 0, power only when it is not.
#   - A row counts towards a rate when status != "failure" and it has a test decision.
# Errors:
#   - Stops when results contain more than one distinct alpha.
#   - Stops when required columns are missing, naming them.
# Never:
#   - Reads or writes files (the store does that).
# Tests: tests/testthat/test-aggregate.R
# ---------------------------------------------------------------------------------------------
# nolint end

#' @export
box::use(./metrics[aggregate_results])
```

The `nolint` markers keep `commented_code_linter` off for the header only, since its lines parse
as R. Internals live in other files in the same folder (`metrics.R`, `eligibility.R`, …). A module may
contain sub-modules; only `__init__.R` decides what is exported.

## 5. Method contract

`methods/` is the main seam of the template. Each method is one sub-folder that exports one
**method spec**:

```r
#' @export
spec <- list(
  name     = "welch_t",          # the only name used anywhere (result column `method`)
  version  = 1L,                 # raise by one when a code change alters results
  defaults = list(),             # default settings; experiments override them
  fit      = function(data, settings) { ... }  # returns a named list of estimates/decisions
)
```

`methods/__init__.R` exports:

- `registry()`: all specs, keyed by name. Adding a method = adding a folder and one line here.
- `run_method(method, data, settings, alpha, rng_states)`: merges defaults with settings, then
  validates, prepares, fits and extracts **inside one `tryCatch()`**, with replicate b's analysis
  RNG state (`rng_states[[b]]`) as `.Random.seed`; the caller's RNG state is restored. Any error
  becomes a standard failure row (`status = "failure"`, `converged = FALSE`, message in
  `error_message`), so one failing replicate never stops a scenario.

Rules carried over from RealiseD:

- **Fixed result columns.** Every method returns the same columns (keys, estimates, SE, df, test
  decision, `alpha`, `converged`, `singular`, `warning_message`, `error_message`,
  `time_seconds`, …); `NA` where a method has no value. The exact list is defined once, in
  `methods/`, and checked by the contract test.
- **One `convergence_status`** per row with fixed precedence:
  `error` > `not_converged` > `converged_singular` > `converged_warning` > `converged_ok`.
  *Converged* means the method's own procedure met its stopping rule. It does not say whether the
  estimate is any good. Each method documents its rule in its header.
- **One shared alpha.** Alpha is passed by the pipeline to every method and recorded per row; a
  method may not set its own.
- **Version bumps are checked.** The golden fixture stores each method's `version`.
  `compare_golden()` fails when a method's golden rows changed but its version did not ("bump
  needed"). The fix is to bump the version, never to regenerate the fixture to make the test pass.
- **Applicability gates** (e.g. skip a slow method for `n > max_n`) are settings of the method and
  give the status `skipped_by_config`, not a failure.

## 6. Pipeline, RNG and parallel running

`pipeline$run_experiment(settings)` runs: validate grid → generate per scenario → run every
requested method per scenario → aggregate → save the run. Generated scenarios and result units go
through `store$cached()`, so reruns reuse every stored file whose key is unchanged and recompute
only the rest (Section 9).

**RNG scheme** (from RealiseD):

- L'Ecuyer-CMRG streams derived from one `seed_base` in the settings.
- Scenario *s* owns one stream per stage: generation and analysis (for methods that draw random
  numbers, such as imputation). The main process derives a scenario's RNG states and sends them
  with its task, so a stochastic method gives the same rows in serial and parallel runs.
- Replicate *b* uses substream *b* of its scenario's stream. Draws therefore do not depend on B,
  on `n_cores`, or on the order tasks run in.
- Streams follow `scenario_id`. `bind_grids()` appends grids, so adding a grid at the end keeps
  the ids and draws of the earlier scenarios. Adding a value inside an existing grid renumbers
  scenarios; the README says so.
- The scheme has a version string that goes into the persistence keys.

**Parallel running:**

- `map_tasks()` uses a PSOCK cluster (`parallel::parLapplyLB()`), which works on Windows.
  `parallel = FALSE` by default; experiment settings set `n_cores` (default: physical cores − 1).
- Workers start with `--no-init-file`, get the main process's `.libPaths()` and `box.path`, and load
  modules with `box::use()`.
- Serial and parallel runs give identical results; `test-parallel.R` checks this.
- Starting a cluster costs a few seconds, so the README notes that smoke runs may be faster in
  serial.

## 7. Experiments and settings

An experiment is one file, `experiments/<name>.R`:

```r
# Experiment: toy_two_arm
# Question: how do Welch, Wilcoxon and an iterative estimator compare on skewed data?
# Expected run time: smoke ~1 min; full ~<estimate> on <machine>.

box::use(R/scenarios, R/methods, R/pipeline)

settings <- function(smoke = FALSE) {
  grid <- scenarios$bind_grids(
    scenarios$build_grid(n = c(10, 20, 50), effect = c(0, 0.5), distribution = c("normal", "lognormal")),
    scenarios$build_grid(n = 200, effect = 0, distribution = "lognormal")
  )
  if (smoke) grid <- grid[1:2, ]
  list(
    name      = "toy_two_arm",
    grid      = grid,
    B         = if (smoke) 3L else 2000L,
    seed_base = 261113L,
    methods   = c("welch_t", "wilcoxon", "iterative_fit", "permutation"),
    method_settings = list(iterative_fit = list(max_iterations = 50L)),
    alpha     = 0.05,
    parallel  = !smoke,
    n_cores   = pipeline$default_n_cores()
  )
}

if (sys.nframe() == 0L) {  # run only when executed as a script, not when sourced by a report or test
  pipeline$run_experiment(settings())
}
```

- **One file per experiment.** Follow-up questions become new experiment files that share the
  modules. The README names the main experiment.
- **`settings()` is the single source of truth.** Reports and tests call the same function, so
  they can rebuild the exact settings without parsing the script or rerunning it.
- **Smoke runs.** `settings(smoke = TRUE)` uses a tiny grid and B and should run in about a
  minute. Its results are kept apart from full runs (they have different settings, so different
  keys). Each experiment's header states the expected time of a smoke run and a full run.
- **Runs are kept apart per experiment; stored files are shared.** Each run has its own folder
  `results/runs/<experiment>/<run key>/`. Generated scenarios and result units are shared by every
  experiment and run that has the same key (Section 9).
- **No logic in experiment files.** Anything beyond building settings and the one call belongs in
  a module.

## 8. Tests

Run from the repo root: `Rscript tests/testthat.R` (fast tests) or with `RUN_SLOW_TESTS=true`.
There is no CI; agents and you run the same commands locally.

| Kind | What | Where |
|---|---|---|
| Interface tests | Behaviour of each module through its exports only; observable outcomes, not internal state | `test-<module>.R` |
| Method contract test | Every method in `registry()` returns the fixed columns and types, turns an error into a failure row, respects `alpha`, has a version | `test-method-contract.R` |
| Golden tests | Each experiment on a tiny grid (B = 2), compared with `fixtures/golden_<experiment>.rds`, ignoring timings, timestamps and paths | `test-golden-<experiment>.R` |
| Parallel = serial | Same results with `parallel = TRUE` and `FALSE` | `test-parallel.R` |
| Lint test | lintr on `R/`, `experiments/`, `tests/`; any finding fails | `test-lint.R` |
| Oracle tests (allowed) | Statistical checks of internals (closed form vs `lmer`, a variance formula vs a reference) | Next to the module's interface tests, named `test-<module>-oracle.R`, loading the internal file with `box::use(R/<module>/<file>)` |
| Slow tests | Monte Carlo checks (type I error near alpha, 1e6-draw distribution checks) | Skipped unless `RUN_SLOW_TESTS=true` |

**Golden workflow** (from RealiseD):

1. A golden test fails after a change that should not affect results → fix the code.
2. After an intended change: bump the version that covers it (the method's, or a shared one), then
   run `compare_golden(experiment, allowed = list(...))` with an explicit list of the differences
   you expect; it fails on anything outside that list.
3. Only then regenerate with `make_golden(experiment, allowed = list(...))`, which repeats the
   check with the same list and refuses to write when it fails, and list the differences and the
   reason in the commit message. Never regenerate "to be safe".

When a module is reorganised to hide more, old tests of its internals are replaced by interface
tests and then deleted. Old and new tests are not both kept.

## 9. Persistence

Agreed in a separate design session on 2026-11-13. First the requirements and the lessons from the
current repos, then the design.

### Requirements

- Rerunning an experiment reuses every stored result whose inputs are unchanged, and recomputes
  only what changed (e.g. one method whose `version` was bumped).
- An interrupted run continues where it stopped.
- A stored result records what produced it: settings, method versions, schema versions, RNG
  scheme, creation time, git commit.
- A result is checked before it is reused: it can be read, its metadata matches its key, and its
  inputs are unchanged.
- Hashes do not depend on the R version.
- Results of different experiments, and smoke runs vs full runs, never overwrite each other.
- Reports can load results by experiment and settings, and stop with a clear message
  ("run experiments/<name>.R first" or "stored with different settings: …") instead of
  recomputing.

### Lessons from the current repos

| | Janssen | RealiseD |
|---|---|---|
| Key | MD5 of `saveRDS()` bytes of a hand-picked config subset + `CACHE_SCHEMA` | `digest(xxhash64, serializeVersion = 3)` of canonicalised metadata |
| Layout | One flat folder of `<name>_<hash>.rds` | Separate stages: generated data, per-method cache shared by runs, run folder with manifest + combined results + aggregation |
| Checks before reuse | Only "file exists" | Readable, metadata matches key, scenario id and source checksum match |
| Code changes | Hand-placed ids in the key (`success_rule_id()`) | Per-method `version` + six schema versions in one `config.R`; golden test catches a missing bump |
| Report access | Committed CSV + JSON (settings, date, git commit) loaded with a settings check | Reports `readRDS()` run folders by hash |
| Git | Cache ignored; final CSV/JSON committed | `.rds` run folders committed (hundreds of files) |
| Weak spots | Hash changes with R version; no checks; save/load code duplicated | Docs and disk drifted (documented `methods/` cache not yet created); large binary files in git |

### Design overview

```mermaid
flowchart LR
  S[settings] --> K1[scenario keys]
  K1 -->|store$cached kind = generated| G[data/generated/&lt;generator&gt;/&lt;scenario key&gt;.rds]
  G --> K2[unit keys]
  K2 -->|store$cached kind = unit| U[results/units/&lt;method&gt;/&lt;unit key&gt;.rds]
  U --> R[results/runs/&lt;experiment&gt;/&lt;run key&gt;/]
  R --> Y[results/summaries/&lt;experiment&gt;/&lt;run key&gt;.csv + .json]
  I[(results/index.sqlite)] -.-> G
  I -.-> U
```

There are two stored stages (generated data and result units), one run record per experiment run,
and one committed summary per full run. Every stored `.rds` is listed in one SQLite index.

### Stored files and their keys

| Kind | Path | Unit | Key covers |
|---|---|---|---|
| Generated data | `data/generated/<generator>/<scenario key>.rds` | One scenario, all B replicates, long format | Scenario parameters, `scenario_id`, `seed_base`, B, generator `version`, data schema version, RNG scheme version |
| Result unit | `results/units/<method>/<unit key>.rds` | One scenario × method, all replicates | Scenario key, method name, resolved settings (defaults merged with overrides), method `version`, alpha, results and convergence schema versions, analysis RNG scheme version |
| Run | `results/runs/<experiment>/<run key>/` | One experiment run | The whole `settings()` output, every method `version`, every schema version, aggregation settings |

- **Keys never include `parallel` or `n_cores`**, because results do not depend on them.
- **Per-scenario generation keys** let the same scenario (same parameters, position, seed and B)
  be generated once and shared across experiments and runs. The result units built on it are
  then shared too. `scenario_id` is in the key because RNG streams follow the row position.
- **Smoke and full runs never collide**: they differ in B and grid, so in every key.
- **Hashing:** `digest::digest(algo = "xxhash64", serializeVersion = 3)` on a canonicalised key
  (names sorted, integers and doubles normalised, `NULL` handled consistently), so keys do not
  depend on the R version or on the order settings were written in.
- **Format:** `.rds`. Files hold only data (no embedded metadata); everything about a file is in
  the index.

### The index

`results/index.sqlite` (RSQLite + DBI) has one row per stored file: path, kind, key, md5, method
or generator and its version, schema versions, creation time, git commit, run time.

- Only the main R process writes to it. Parallel workers return their results; the main process
  stores them. SQLite locking and transactions keep two R sessions running experiments at once
  safe.
- The index is gitignored and **cannot be rebuilt** from the files (they carry no metadata).
  Losing it means recomputing everything, so back it up with the rest of `results/`.

### Reuse checks and writing

`store$cached(kind, key, compute)`:

1. Hash the key and look it up in the index.
2. **Reuse** only when the key has an index entry, the file exists and its md5 matches the index.
3. Otherwise call `compute()`, with a message saying why (no entry, file missing, md5 mismatch).
4. Write atomically: save to a temporary file in the target folder, then rename, so a crash never
   leaves a half-written file that looks valid. Then insert or replace the index row.

### Code changes and schema versions

- **Code changes** are tracked by hand: an integer `version` per method and per generator, raised
  by one when a change alters results. The golden test fails with "bump needed" when golden rows
  change while the version did not (Section 5). Edits that don't change results (comments,
  styling, refactors) recompute nothing.
- **Schema versions** live in the module that owns the format, next to the code they guard:
  `generate/` exports the data schema version, `methods/` the results and convergence-status
  versions, `aggregate/` the aggregation version, `pipeline/` the RNG scheme versions. The
  pipeline puts them into the keys. Bumping one changes every key that depends on it.

### Runs and summaries

A run folder `results/runs/<experiment>/<run key>/` (gitignored) holds:

- `manifest.rds`: per scenario × method the status (`success`, `skipped_existing`,
  `skipped_by_config`, `failure` with message), the unit key and path, versions and timing; the
  settings; creation time and git commit.
- `combined.rds`: all replicate rows of the run plus the scenario grid.
- `aggregation.rds`: the output of `aggregate$aggregate_results()`.

Every run also writes a **summary**: `results/summaries/<experiment>/<run key>.csv` (the
aggregation table) and `<run key>.json` (settings, versions, run key, creation time, git commit).

- Full-run summaries are the **only results committed to git**.
- Smoke runs write their summary as `<run key>_smoke.csv/.json`; `.gitignore` excludes those.

`.gitignore` therefore ignores `results/*` and `data/*` with exceptions for `results/summaries/`,
`.gitkeep` files and `data/test/`, and a rule `results/summaries/**/*_smoke.*`.

### Loading results in reports

`report$load_results(experiment, settings, level = "summary")`:

- Computes the run key from `settings` (the experiment's own `settings()` function) and the
  current versions, so there is no guessing which run is "latest".
- `level = "summary"` (default) reads the committed summary, so reports render on any clone.
- `level = "replicate"` reads `combined.rds` from the local run folder.
- Stops with "run experiments/<name>.R first" when the files are missing. Because the run key
  includes the settings and versions, a stored run made with other settings is never loaded
  silently.

### Clean-up

`store$prune(keep, dry_run = TRUE)`:

- `keep` defaults to the latest run per experiment plus every run that has a committed summary.
- Lists every stored file no kept run refers to (through the run manifests), with total size.
- Deletes those files and their index rows only with `dry_run = FALSE`.

`store$list_files()` shows what is stored, its size and which runs use it.

### Verify when building

Closed on 2026-11-16; the outcomes are in `BACKLOG.md` (Verified, Known limitations):

- `file.rename()` replaces an existing target (R 4.6, Windows); the store tests keep checking it.
- SQLite locking on OneDrive or network drives: not tested; the README and the store header say
  to keep the results and data roots on a local disk.
- Index growth: with 20,000 units a lookup takes 4-13 ms and `list_files()` 2.5 s.

## 10. Documentation for humans and agents

| File | Audience | Holds |
|---|---|---|
| `README.md` | Humans | The study in a few paragraphs, the model, the experiments (main one first) with their run times, how to run, where results are, how to read them. Short: details live in module headers. |
| `CLAUDE.md` | Agents | The rules below. |
| `CONTEXT.md` | Both | Glossary of domain terms; each with a definition and an _Avoid_ line (as both repos have now). Code, reports and plans use these terms. |
| `R/*/__init__.R` header | Both | Each module's interface (Section 4). |
| `plans/YYYY-MM-DD-topic.md` | Both | Agreed plans before larger changes; status updated when done. |
| `BACKLOG.md` | Both | Open issues, known limitations, ideas, grouped by topic. |
| `NEW_PROJECT.md` | You | Setup checklist (Section 13). |

**`CLAUDE.md` outline:**

1. What this repo is (one line) and the map of modules (one line each, pointing to headers).
2. Commands: run tests, run slow tests, run an experiment, smoke run, render a report, lint,
   style, `renv::status()`.
3. Windows notes: `Rscript -e` with multi-line code crashes on this R build, so put the code in a
   file; use `--no-init-file` with `R_LIBS` set when `.Rprofile`/renv hangs at startup; `|` inside
   `-e` is treated as a pipe.
4. Rules:
   - Use modules only through their exports; add an export only with a header update.
   - Bump a method's `version` when its results change; never regenerate golden fixtures to make
     a test pass.
   - New code must be lint-clean; run the test suite before saying a change is done.
   - Before a smoke or full run, estimate its run time and ask.
   - Reports never compute; they load stored results.
   - Delete replaced code; don't add `deprecated/` folders.
   - Use `CONTEXT.md` terms; add a term there when you introduce one.
   - Larger changes start with a plan in `plans/`.
5. Where things go: new method → `R/methods/<name>/` + registry line + contract test passes;
   new question → `experiments/<name>.R` + golden test; external code → `reference/<source>/`.

## 11. Dependencies and style

- **renv from day one.** `renv.lock`, `.Rprofile` activates the project library, `dependencies.R`
  lists packages renv's scan cannot see (testthat, styler, lintr), `.renvignore` excludes
  `reference/`, `results/`, `data/`, `reports/`, `meeting_notes/`, `supplementary_material/`.
  Adding a package: install, use, `renv::snapshot()`, commit the lockfile.
- **Base packages:** box, digest, RSQLite + DBI (store index), testthat, withr, lintr, styler,
  here (reports), ggplot2 (report module), quarto. The toy study needs nothing beyond `stats`.
- **Style:** styler with the tidyverse style and 2-space indent. `.lintr`: default linters, line
  length 120, `<-`, `->` and `=` allowed, `snake_case` names with an exception for statistical
  matrix notation (parts may be acronyms such as `SE`, `MSE`, `CI` or capitals followed by
  lowercase/digits, e.g. `D_tilde`, `K_mi`). Check again whether `object_usage_linter` works with
  box (RealiseD switched it off only because sourced scripts can't see each other).

## 12. Code lifecycle and reference code

- **Delete replaced code and reports.** Git history keeps them. The commit message (and, for
  bigger removals, a line in `BACKLOG.md`) says what was removed and which commit or tag still
  has it.
- **`reference/<source>/`** holds code from collaborators or papers that the study reimplements
  (e.g. RealiseD's `alvaro_cbc/`, `stijn_lspim/`; Janssen's `external/alemu/`). The original files
  stay unchanged; `DIFFERENCES.md` lists what the template's implementation does differently and
  why. It is never sourced, linted or scanned by renv. Comparisons with reference code are done
  in an experiment, so their results are stored like any other.

## 13. Toy study and new-project checklist

**Toy study `toy_two_arm`:** two arms of size n from a normal or a lognormal distribution, with a
location shift `effect` (0 for the null).

| Method | Role in the template |
|---|---|
| `welch_t` | Estimate, SE, df, t-test decision: exercises every estimate column |
| `wilcoxon` | Test decision only (estimate columns `NA`): exercises a method without estimates, like LSPIM |
| `iterative_fit` | A small iterative estimator (e.g. a Huber M-estimate of the shift) with `max_iterations`: exercises `not_converged`, warnings and, with a forced failure in tests, the failure row |
| `permutation` | A permutation test of the mean difference with `n_permutations`: a method that draws random numbers, so it exercises the analysis RNG stream (serial = parallel, independent of B and scenario order) |

Aggregation shows bias, MSE, coverage, type I error, power, convergence shares and run time. The
smoke run takes seconds; the golden test uses two scenarios and B = 2.

**`NEW_PROJECT.md` checklist** (created with the template): it keeps the toy study until the new
model and first method exist, then deletes every toy file and points the generic tests at the new
study through one file, `tests/testthat/helper-study.R` (the study under test). Tests of the toy
study itself are in `tests/testthat/test-toy.R` and are deleted with it. The checklist itself is
in `NEW_PROJECT.md`.

## 14. Decision log

| Topic | Decision |
|---|---|
| Scope | R simulation studies |
| Creation | GitHub template repository `simulation_study_template` |
| Agent focus | First class: `CLAUDE.md`, `CONTEXT.md`, `plans/`, interface headers |
| Module mechanism | `box` modules under `R/` |
| Module set | Fixed pipeline modules: scenarios, generate, methods, pipeline, aggregate, store, report |
| Method contract | RealiseD-style registry: name, version, defaults, fit; shared `run_method()` error boundary |
| Experiments | Several per repo, one file each |
| Settings | `settings(smoke = FALSE)` function in the experiment file |
| RNG / parallel | Built in: L'Ecuyer streams per scenario and stage, substream per replicate; PSOCK |
| Tests | Interface tests, method contract test, golden test per experiment, lint test; oracle tests allowed next to the module; slow tests gated |
| Generic tests | Take the study-specific values (experiment, grid, methods) from `tests/testthat/helper-study.R`; toy tests in `test-toy.R` |
| CI | None |
| Dependencies | renv from day one |
| Style | RealiseD's styler/lintr rules with the statistical-notation exception |
| Module docs | Header in each module's `__init__.R` |
| Top-level docs | `README.md` (humans), `CLAUDE.md` (agents), `CONTEXT.md` (glossary) |
| Reports | Read stored results only |
| Old code | Delete; git history keeps it |
| Reference code | Top-level `reference/<source>/` with `DIFFERENCES.md` |
| Toy study | Two-arm comparison (Welch, Wilcoxon, an iterative estimator that can fail); deleted using `NEW_PROJECT.md` |
| Non-code folders | `meeting_notes/` at top level; `supplementary_material/{papers, R_package_manuals, derivations}`; `plans/` + `BACKLOG.md`; `reports/{drafts, final}`; no `research_question/` |
| Generated data | Stored, one `.rds` per scenario under `data/generated/<generator>/`, keyed per scenario |
| Result units | One `.rds` per scenario × method under `results/units/<method>/`, shared across experiments and runs by key |
| Index | One SQLite index (`results/index.sqlite`); files hold only data; index not rebuildable, so back it up |
| Reuse checks | Index entry + file exists + md5 match; atomic writes (temp file, then rename) |
| Code changes | Manual `version` per method and generator, checked by the golden test |
| Schema versions | In the module that owns each format |
| Runs | `results/runs/<experiment>/<run key>/`, run key = hash of settings + versions; manifest, combined rows, aggregation |
| Git | Only full-run summaries (`results/summaries/<experiment>/<run key>.csv` + `.json`) |
| Store interface | `cached()`, `save_run()`, `load_run()`, `prune()`, `list_files()` |
| Report loading | Summary by default (works on any clone); replicate level from the local run folder |
| Clean-up | `store$prune()`: keeps the latest run per experiment and runs with committed summaries; dry run by default |
