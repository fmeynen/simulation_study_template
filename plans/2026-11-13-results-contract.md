# Plan: full results contract (issue #4)

Status: done when issue #4 closes.

Two methods join `welch_t`: `wilcoxon` (test decision only) and `iterative_fit` (a Huber
M-estimate of the shift). `run_method()` gets its error boundary, warning capture, applicability
gates and the convergence-status precedence; aggregation gets convergence shares and run time.

## Decisions

- **Error boundary**: `run_method()` calls `fit()` inside one `tryCatch()` per replicate. An error
  gives a failure row: `status = "failure"`, `converged = FALSE`, `convergence_status = "error"`,
  the message in `error_message`, the other value columns `NA`. A fit that breaks the contract
  (unknown output names, values that are not length 1) still stops `run_method()`: that is a bug
  in the method, not a failing replicate.
- **Warnings**: caught with `withCallingHandlers()` and muffled; their messages, joined with
  `"; "`, go into `warning_message` (`NA` without warnings). They are kept on failure rows too.
- **Applicability gate**: a method spec may have `applies(data, settings) -> TRUE/FALSE`, checked
  per replicate before `fit()`, inside the error boundary (an error, or a value other than
  `TRUE`/`FALSE`, gives a failure row). Its threshold is an ordinary setting (`iterative_fit` has
  `max_n`, default `Inf`). `FALSE` gives `status = "skipped_by_config"`,
  `convergence_status = "skipped"`, every value column `NA`.
- **Convergence status**: `methods$convergence_statuses` holds, in order, `error`,
  `not_converged`, `converged_singular`, `converged_warning`, `converged_ok` (the precedence of a
  row that ran) and `skipped` (a row that did not run). `converged = NA` or `singular = NA` from a
  fit counts as no claim (converged, not singular).
- **Versions**: methods exports `results_schema_version` (raised to 2: the columns now carry
  failures, warnings and gates) and `convergence_status_version` (1). aggregate exports
  `aggregation_version` (1).
- **Aggregation**: adds `prop_<status>` for each of the six statuses (over every row, so they sum
  to 1) and `mean_time_seconds` (over rows with a time; skipped rows have none). The required
  columns now include `convergence_status` and `time_seconds`.
- **wilcoxon**: `stats::wilcox.test()`, two-sided; `p_value` and `reject` only.
- **iterative_fit**: Huber M-estimate of each arm's location with one pooled MAD scale (fixed),
  by iteratively reweighted means from the arm medians; the shift is the difference. With an
  intercept and a treatment dummy the Huber equations split per arm, so this is the Huber
  regression estimate. Sandwich SE per arm, t reference with `n0 + n1 - 2` df. Stopping rule:
  the largest change in an arm's location is below `tolerance * scale`, within `max_iterations`;
  otherwise `converged = FALSE` with a warning and the last iterate. When no residual of an arm
  lies within the Huber threshold the sandwich variance is undefined: `singular = TRUE`, the
  estimate only.
- **Experiment**: `toy_two_arm` runs all three methods, `iterative_fit` with `max_iterations = 50`.

## Tests (seams agreed with the user)

- `run_method()` / `registry()`: `test-method-contract.R`, looping over every registered method
  (injected error, gate, precedence, warnings) plus `iterative_fit` with `max_iterations = 1`.
  Slow tests: type I error near alpha under the null for each method.
- `aggregate_results()`: `test-aggregate.R` on hand-built rows.
- The experiment script: `test-experiments.R` (smoke settings).
