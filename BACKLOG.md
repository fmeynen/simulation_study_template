# Backlog

Open issues, known limitations and ideas, grouped by topic.

## Build the template

- Build the modules under `R/` (TEMPLATE_DESIGN.md Sections 4-9), the toy study `toy_two_arm`
  (Section 13) and the tests (Section 8).

## Verify when building

- `box.path` from `.Rprofile` with Quarto renders in `reports/` and with PSOCK workers. Verified
  with renv active from tests and from experiment scripts run as `Rscript <file>` from the repo
  root (`tests/testthat/test-box-path.R`).
- Whether `file.rename()` replaces an existing target on Windows, or needs a delete first.
- SQLite locking on network or synced drives (OneDrive).
- Index growth and lookup speed with tens of thousands of result units.

## Known limitations

- `styler::style_dir()` rewrites box imports such as `box::use(tests/testthat/fixtures/box_probe)`
  to `tests / testthat / fixtures / box_probe` (found on 2026-11-13 with styler 1.11.0). box still
  accepts this form, but it is not the style we want. Until it is fixed, check the diff after
  styling and undo changes inside `box::use()`. A fix to look at: the box-aware styling functions
  in `box.linters`.

## Ideas

- Evaluate the `box.linters` package as a box-aware replacement for `object_usage_linter`, which is
  off because of false positives with box imports (docs/adr/0001-object-usage-linter-off.md).
