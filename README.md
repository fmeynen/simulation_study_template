# Simulation study template

A GitHub template repository for R simulation studies. It ships a small toy study (`toy_two_arm`)
that runs end to end; you replace the toy parts with your own model and methods
(see [NEW_PROJECT.md](NEW_PROJECT.md)).

> Status: the folder layout exists; the modules, the toy study and the tests are not built yet.
> The design is in [TEMPLATE_DESIGN.md](TEMPLATE_DESIGN.md).

## The study

_What question the study answers, the data-generating model and the methods compared._

## Experiments

| Experiment | Question | Smoke run | Full run |
|---|---|---|---|
| `toy_two_arm` (main) | How do Welch, Wilcoxon and an iterative estimator compare on skewed data? | _tbd_ | _tbd_ |

## How to run

```sh
Rscript -e "renv::restore()"           # once, to install the pinned packages
Rscript experiments/toy_two_arm.R      # full run
Rscript tests/testthat.R               # fast tests
```

Smoke runs use `settings(smoke = TRUE)` and may be faster in serial, because starting a cluster
costs a few seconds. With `parallel = TRUE` in the settings a run uses `n_cores` workers (default:
`pipeline$default_n_cores()`, the physical cores minus one); the results are the same as in serial. Adding a value inside an existing scenario grid renumbers the scenarios and
changes their random draws; add new grids at the end with `bind_grids()` instead.

## Reports

Reports in `reports/` only load stored results (`report$load_results()`); they never run an
experiment. Render them from the repo root, so `.Rprofile` sets up renv and `box.path`:

```sh
quarto render reports/drafts/toy_two_arm.qmd                 # from the committed full-run summary
quarto render reports/drafts/toy_two_arm.qmd -P smoke:true   # after a smoke run
```

## Where the results are

- `results/summaries/<experiment>/<run key>.csv` + `.json`: committed summaries of full runs.
- `results/runs/`, `results/units/`, `data/generated/` and `results/index.sqlite`: local only.
  A rerun reuses every stored file whose key is unchanged, and an interrupted run resumes where
  it stopped; a message says why a file is recomputed (no index entry, file missing, md5
  mismatch).
- The index cannot be rebuilt from the files (they hold only data): losing it means recomputing
  everything. Back up `results/` as a whole (with `data/generated/`), and keep both on a local
  disk, not OneDrive or a network drive, where SQLite locks are unreliable.
