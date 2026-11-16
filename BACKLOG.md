# Backlog

Open issues, known limitations and ideas, grouped by topic.

## Build the template

- Build the modules under `R/` (TEMPLATE_DESIGN.md Sections 4-9), the toy study `toy_two_arm`
  (Section 13) and the tests (Section 8).

## Verify when building

- `box.path` from `.Rprofile` with PSOCK workers. Verified with renv active from tests and from
  experiment scripts run as `Rscript <file>` from the repo root (`tests/testthat/test-box-path.R`).
- `box.path` from `.Rprofile` with Quarto renders in `reports/`. Verified with renv active from
  tests and from experiment scripts run as `Rscript <file>` from the repo root
  (`tests/testthat/test-box-path.R`).
- SQLite locking on network or synced drives (OneDrive).
- Index growth and lookup speed with tens of thousands of result units.

## Verified

- Quarto renders in `reports/` get `box.path` and renv from the `.Rprofile` only when
  `quarto render` runs from the repo root, because Quarto starts R in the working directory. From
  `reports/drafts/` neither is set, and the draft report stops with the command to use (verified
  on 2026-11-16 with Quarto 1.10.18; the slow tests in `tests/testthat/test-report.R` render the
  draft report).
- `file.rename()` replaces an existing target, so the store's atomic writes need no delete first
  (verified on 2026-11-13 with R 4.6, Windows). The store tests overwrite a run's files and a
  changed unit file, so this stays checked; the write keeps a delete-and-retry fallback.

- PSOCK workers start with `--no-init-file`, so they read neither `.Rprofile` nor renv; the
  pipeline gives them the main process's `.libPaths()` and `box.path` and they load modules with
  `box::use()` (verified on 2026-11-16 with R 4.6.1, Windows; `tests/testthat/test-parallel.R`
  runs the toy smoke experiment on a cluster).

## Known limitations

- `styler::style_dir()` rewrites box imports such as `box::use(tests/testthat/fixtures/box_probe)`
  to `tests / testthat / fixtures / box_probe` (found on 2026-11-13 with styler 1.11.0). box still
  accepts this form, but it is not the style we want. Until it is fixed, check the diff after
  styling and undo changes inside `box::use()`. A fix to look at: the box-aware styling functions
  in `box.linters`.

- `commented_code_linter` flags interface-header lines that parse as R (`f(x) -> data.frame`,
  `# Tests: tests/testthat/test-x.R`). Headers that have such lines are wrapped in
  `# nolint start: commented_code_linter.` / `# nolint end`; the linter stays on elsewhere, since
  commented-out code is dead code. The header example in TEMPLATE_DESIGN.md Section 4 does not show
  the markers yet (found on 2026-11-13 with lintr 3.4.0).

## Ideas

- Evaluate the `box.linters` package as a box-aware replacement for `object_usage_linter`, which is
  off because of false positives with box imports (docs/adr/0001-object-usage-linter-off.md).
