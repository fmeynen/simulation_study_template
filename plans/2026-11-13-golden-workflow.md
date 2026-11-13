# Plan: golden workflow (issue #5)

Status: done when issue #5 closes.

A golden test runs an experiment on a tiny grid and compares its result rows with a stored
fixture. It catches unintended changes to results and missing version bumps.

## Decisions

- **Where**: a box module `tests/testthat/fixtures/golden.R` (TEMPLATE_DESIGN.md Section 4 puts
  the fixtures and these functions under `fixtures/`), loaded with
  `box::use(tests/testthat/fixtures/golden)`. Fixtures are `fixtures/golden_<experiment>.rds`.
- **Golden run**: the experiment's full `settings()` with the first two scenarios and `B = 2`.
  It does not use the smoke settings, so changing the smoke grid does not change the fixture.
- **Golden run object**: `list(rows, versions)`. `rows` are the result rows without the ignored
  columns; `versions` holds `methods` (each method's `version`) and `shared` (`generate$version`,
  `generate$data_schema_version`, `methods$results_schema_version`,
  `methods$convergence_status_version`).
- **Ignored columns**: timings (`time_seconds`, `*_seconds`), timestamps (`*_at`, and any
  `POSIXt`/`Date` column) and paths (`path`, `*_path`).
- **Comparison**: per method, rows keyed by `scenario_id` and `replicate`. Doubles are equal
  when `|a - b| <= 1e-8 * max(1, |b|)` (relative, absolute below 1); `NA`, `NaN` and `Inf` must
  match. A method added, removed or with other row keys is a difference of that method.
- **`allowed`**: a named list keyed by method; each entry is a character vector of result
  columns that may differ, or `"*"` for any difference of that method.
- **Bump needed**: a method's rows changed, its version did not, and no shared version changed.
  This fails even when the difference is allowed: the fix is to bump the version.
- **Version changes** alone are not differences; `make_golden()` reports them.
- **`make_golden(experiment, allowed = list())`**: when a fixture exists, runs the same check as
  `compare_golden()` with the same `allowed` and refuses to write when it fails. It refuses to
  write the committed fixture while tests run (`testthat::is_testing()`). It reports the
  differences it accepts, for the commit message.

## Tests (seams agreed with the user)

- `test-golden-toy_two_arm.R`: `compare_golden("toy_two_arm")` against the committed fixture.
- `test-golden.R`: `compare_golden()` and `make_golden()` through their exports, with a `current`
  run changed by hand and a temporary `fixture` path.
