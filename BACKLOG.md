# Backlog

Open issues, known limitations and ideas, grouped by topic.

## Verify when building

All items are closed; outcomes are under Verified and Known limitations.

## Verified

- `box.path` and renv from `.Rprofile` reach tests and experiment scripts run as `Rscript <file>`
  from the repo root (`tests/testthat/test-box-path.R`).
- Quarto renders in `reports/` get `box.path` and renv from the `.Rprofile` only when
  `quarto render` runs from the repo root, because Quarto starts R in the working directory. From
  `reports/drafts/` neither is set, and the draft report stops with the command to use (verified
  on 2026-11-16 with Quarto 1.10.18; the slow tests in `tests/testthat/test-report.R` render the
  draft report).
- PSOCK workers start with `--no-init-file`, so they read neither `.Rprofile` nor renv; the
  pipeline gives them the main process's `.libPaths()` and `box.path` and they load modules with
  `box::use()` (verified on 2026-11-16 with R 4.6.1, Windows; `tests/testthat/test-parallel.R`
  runs the study's smoke experiment on a cluster).
- `file.rename()` replaces an existing target, so the store's atomic writes need no delete first
  (verified on 2026-11-13 with R 4.6, Windows). The store tests overwrite a run's files and a
  changed unit file, so this stays checked; the write keeps a delete-and-retry fallback.
- Index growth: with 20,000 result units stored (tiny values), storing one took 26.5 ms on
  average (compute, file, md5 and index row), `store$lookup()` 4-13 ms, `store$cached()` reuse
  4 ms, `store$list_files()` 2.5 s, and the index was 4.5 MB (measured on 2026-11-16, Windows 11,
  R 4.6.1, local disk). Lookups at 20,000 units cost about 1-13 s per thousand units, small next
  to the methods' run time.
- Every command in `CLAUDE.md` section 2 works (checked on 2026-11-16, Windows 11, R 4.6.1,
  Quarto 1.10.18, lintr 3.4.0, styler 1.11.0), and `NEW_PROJECT.md` works on a fresh clone
  (steps 1-2: `renv::restore()` 1 min, fast tests pass; steps 5-7 with a stand-in study of two
  copied methods and a new experiment, the toy generator kept: every toy file the checklist
  names deleted, and all tests, slow ones included, pass).

## Known limitations

- SQLite locking on OneDrive and network drives was not tested: no such drive was available.
  SQLite's own documentation says its file locks are unreliable there, so the README and the
  store header say to keep the results and data roots on a local disk.

- `styler::style_dir()` rewrites box imports such as `box::use(tests/testthat/fixtures/box_probe)`
  to `tests / testthat / fixtures / box_probe` (found on 2026-11-13 with styler 1.11.0; on
  2026-11-16 these were the only changes it made). box still accepts this form, but it is not the
  style we want. Until it is fixed, check the diff after styling and undo changes inside
  `box::use()`. A fix to look at: the box-aware styling functions in `box.linters`. styler 1.11.0
  has no `dry_run` argument for `style_dir()`.

- `commented_code_linter` flags interface-header lines that parse as R (`f(x) -> data.frame`,
  `# Tests: tests/testthat/test-x.R`). Headers that have such lines are wrapped in
  `# nolint start: commented_code_linter.` / `# nolint end` (as the header example in
  TEMPLATE_DESIGN.md Section 4 shows); the linter stays on elsewhere, since commented-out code is
  dead code (found on 2026-11-13 with lintr 3.4.0).

## Ideas

- Evaluate the `box.linters` package as a box-aware replacement for `object_usage_linter`, which is
  off because of false positives with box imports (docs/adr/0001-object-usage-linter-off.md).
- The loop that runs each replicate with its RNG state (`assign(".Random.seed", ...)` inside
  `withr::with_preserve_seed()`) has four copies: `R/generate/toy.R`, `R/methods/run.R`,
  `first_draws()` in `tests/testthat/helper-rng.R` and the inline `second_draws` in
  `tests/testthat/test-method-contract.R`. Possible fix: keep the two production copies (each
  module keeps its own RNG invariant, and a shared helper would need a new module because
  `methods` cannot import `pipeline`), and remove the test copy by generalising
  `first_draws(states, draw)` so the contract test reuses it (review of #21).
- The shared versions of the golden workflow are listed twice: in `golden_run()`
  (`tests/testthat/fixtures/golden.R`) and, as part of the run versions, in `run_versions()`
  (`R/pipeline/run.R`). A new shared version needs edits in the golden code, the golden header
  and `CONTEXT.md`. Possible fix: build the golden shared versions from
  `pipeline$run_versions()`, without `methods` and `aggregation` (review of #22).
- The test "a golden run is serial: it starts no cluster" (`tests/testthat/test-golden.R`) looks
  for the literal "worker(s)" in the run's messages, from `R/pipeline/run.R`. The pipeline header
  only says it reports "the number of workers when parallel", so a reworded message would let the
  test pass without checking anything. Possible fix: state the exact message in the pipeline
  header, or let the run report whether it was parallel (review of #22).
