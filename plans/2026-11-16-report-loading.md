# Plan: report loading (issue #9)

Status: done when issue #9 closes.

Reports load stored results; they never compute. `report$load_results()` finds the run from the
experiment's own `settings()` and the current versions (TEMPLATE_DESIGN.md Section 9, "Loading
results in reports"). Table and plot helpers turn the loaded results into report output, and a
draft Quarto report for `toy_two_arm` uses them.

## Decisions

- **Versions are the pipeline's.** The pipeline already assembles the versions in the run key
  (`run_versions()`, private). It becomes an export, `pipeline$run_versions(settings)`, so the
  report computes the same key the pipeline wrote, without a second copy of the list.
- **Store reads the summary.** New export `store$load_summary(experiment, run_key, smoke)`: the
  summary CSV as a data frame. It stops for a missing summary, naming the experiment, the run
  key and the file looked for, and says to run `experiments/<experiment>.R` first (as
  `load_run()` does).
- **`report$load_results(experiment, settings, level = c("summary", "replicate"))`**:
  - `settings` is the list `settings()` (or `settings(smoke = TRUE)`) returns; it stops when
    `settings$name` is not `experiment`.
  - Run key: `store$run_key(settings, pipeline$run_versions(settings))`.
  - `"summary"`: `store$load_summary()`, the aggregation table (works on any clone for a full
    run, since full summaries are committed).
  - `"replicate"`: the result rows of `combined.rds` from the local run folder
    (`store$load_run()`), with the scenario columns of the grid in front, so a plot can use them.
  - Errors from the store pass through; both name the run and say to run the experiment first.
    A run with other settings has another key, so it is never loaded.
- **Helpers** (input: the summary-level table):
  - `table_metric(summary, metric)`: one row per scenario where some method has a value
    (scenario columns), one column per method holding `metric`. Reshaping only.
  - `plot_metric(aggregation, metric, x = NULL)`: ggplot, `metric` against the scenario
    parameter `x` (default: the first), one line and colour per method, faceted by the other
    scenario parameters that vary among the rows with a value.
  - After review: the helpers' argument is `aggregation` (it holds the aggregation table;
    "summary table" is on that term's _Avoid_ line); `run_versions()` stops on an unregistered
    method, so a typo gives that error, not "run the experiment first".
  - `theme_report()`: the shared ggplot theme; `plot_metric()` uses it.
  - Scenario columns: the columns before `method` in the aggregation table, minus `scenario_id`.
- **Draft report** `reports/drafts/toy_two_arm.qmd`: sources `experiments/toy_two_arm.R` for
  `settings()`, loads the summary, shows tables and plots. A `smoke` parameter (default `false`)
  renders from a smoke run's summary instead.
- **Rendering**: from the repo root, `quarto render reports/drafts/toy_two_arm.qmd`. Quarto
  starts R in the working directory, so the `.Rprofile` sets `box.path` and activates renv only
  from the repo root (checked on 2026-11-16 with Quarto 1.10.18). The report's first chunk stops
  with that command when `box.path` is not set.
- **ggplot2**: its line leaves the "not built yet" block of `dependencies.R`, since renv's scan
  now sees the `ggplot2::` calls in `R/report/`.

## Work items

- [x] `pipeline$run_versions()` export + test
- [x] `store$load_summary()` + tests
- [x] `R/report/`: `load_results()`, `table_metric()`, `plot_metric()`, `theme_report()` +
      `tests/testthat/test-report.R`
- [x] Draft report `reports/drafts/toy_two_arm.qmd` renders (slow test); `BACKLOG.md` Quarto
      item; docs (`CONTEXT.md`, `README.md`, `dependencies.R`)
