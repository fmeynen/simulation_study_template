# Simulation study template

A GitHub template repository for R simulation studies. It ships a small toy study (`toy_two_arm`)
that runs end to end; you replace the toy parts with your own model and methods
(see [NEW_PROJECT.md](NEW_PROJECT.md)).

> Status: built. The seven modules under `R/`, the toy study, its draft report and the tests are
> done. The design is in [TEMPLATE_DESIGN.md](TEMPLATE_DESIGN.md); each module's interface is the
> header of its `R/<module>/__init__.R`.

## The study

<!-- Toy section: replace it with your own study (NEW_PROJECT.md). -->

**Question.** How do Welch's t-test (`welch_t`), the Wilcoxon rank-sum test (`wilcoxon`), a
Huber M-estimate of the shift (`iterative_fit`) and a permutation test of the mean difference
(`permutation`) do on normal and on skewed data?

**Model.** Two arms of size `n`. The control arm is drawn from N(0, 1) (`normal`) or exp(N(0, 1))
(`lognormal`); the treatment arm is drawn from the same distribution and shifted by `effect`, so
`effect` is the true difference in means (0 for the null).

**Methods.** `welch_t` gives an estimate, SE, CI and test decision; `wilcoxon` gives a test
decision only; `iterative_fit` is iterative, with `max_iterations` and a stopping rule, so it can
fail to converge; `permutation` draws random numbers (from each replicate's analysis RNG
substream) and gives an estimate and a test decision. The aggregation table holds bias, MSE, coverage, type I error, power, the
convergence shares and the mean run time per scenario x method.

## Experiments

| Experiment | Question | Smoke run | Full run |
|---|---|---|---|
| `toy_two_arm` (main) | How do Welch, Wilcoxon, a Huber M-estimate and a permutation test compare on normal and skewed data? | 2 scenarios, B = 3: 1 s (serial) | 13 scenarios, B = 2000: 2.3 min (parallel, 3 workers); about 4 min serial (estimate) |

Run times measured on 2026-11-16 on a Windows 11 laptop (4 physical cores, R 4.6.1) with an
empty store, without R start-up (3 s). A rerun that reuses every stored file takes a few seconds.

## How to run

Run everything from the repo root.

```sh
Rscript -e "renv::restore()"                 # once, to install the pinned packages
Rscript experiments/toy_two_arm.R            # full run
Rscript tests/testthat.R                     # fast tests (about 1 min)
RUN_SLOW_TESTS=true Rscript tests/testthat.R # all tests, including the slow ones
```

A smoke run checks a change end to end in seconds. Put this in a script file and run it with
`Rscript` (multi-line `Rscript -e` code crashes on Windows):

```r
source("experiments/toy_two_arm.R")
pipeline$run_experiment(settings(smoke = TRUE))
```

Smoke runs are serial: starting a cluster costs a few seconds. With `parallel = TRUE` in the
settings, as in the full run, a run uses `n_cores` workers (default:
`pipeline$default_n_cores()`, the physical cores minus one); the results are the same as in
serial.

> **Scenario numbering.** Scenarios are numbered by their position in the grid, and each
> scenario's random draws follow its `scenario_id`. Adding a value inside an existing
> `build_grid()` call renumbers the scenarios and changes their draws, so nothing stored is
> reused. Add new scenarios as a new grid at the end with `bind_grids()` instead.

## Reports

Reports in `reports/` only load stored results (`report$load_results()`); they never run an
experiment. Render them from the repo root, so `.Rprofile` sets up renv and `box.path`:

```sh
quarto render reports/drafts/toy_two_arm.qmd                 # from the committed full-run summary
quarto render reports/drafts/toy_two_arm.qmd -P smoke:true   # after a smoke run
```

## Where the results are

- `results/summaries/<experiment>/<run key>.csv` + `.json`: summaries of full runs (the
  aggregation table; the settings and versions). They are the only results committed to git, so
  reports render on any clone.
- `results/runs/<experiment>/<run key>/`: the run folder (manifest, result rows, aggregation);
  local only. Smoke-run summaries get the `_smoke` suffix and are not committed.
- `results/units/`, `data/generated/` and `results/index.sqlite`: the stored result units and
  generated data, and their index; local only. A rerun reuses every stored file whose key is
  unchanged, and an interrupted run resumes where it stopped; a message says why a file is
  recomputed (no index entry, file missing, md5 mismatch).
- The index cannot be rebuilt from the files (they hold only data): losing it means recomputing
  everything. Back up `results/` as a whole (with `data/generated/`), and keep both on a local
  disk, not OneDrive or a network drive, where SQLite locks are unreliable.
- `store$list_files()` shows what is stored; `store$prune()` lists, and with `dry_run = FALSE`
  deletes, the stored files no kept run uses.
