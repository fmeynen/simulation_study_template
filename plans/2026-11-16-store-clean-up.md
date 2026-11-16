# Plan: store clean-up (issue #10)

Status: done when issue #10 closes.

`store$list_files()` shows what is stored and which runs use it; `store$prune()` deletes the
stored files no kept run refers to (TEMPLATE_DESIGN.md Section 9, "Clean-up").

## Decisions

- **Stored files are the index rows.** Both functions read the index: a file on disk without an
  index row is never reused by `cached()`, so it is not listed (it is overwritten when its key is
  computed again). A row whose file is missing is listed with size NA.
- **What a run refers to**, through its manifest's units table: the result units whose path is
  in `unit_path`, and the generated data whose index key is in `scenario_key` (the key of a
  generated file is its scenario key, so the generator name is not needed). A manifest without
  these columns refers to nothing.
- **Runs** are the run folders with a manifest: `<results root>/runs/<experiment>/<run key>/`.
- **`list_files()`** -> data frame, one row per stored file, sorted by path: `path` (relative
  to the root of its kind, as the index records it), `kind`, `source`, `source_version`,
  `size_bytes`, `created_at`, `n_runs`, `runs` (`<experiment>/<run key>` of every run using
  it, joined by ", "; "" when none).
- **`default_keep()`** (new export) -> the run keys `prune()` keeps by default: the latest run
  per experiment (largest manifest `created_at`; runs tied at the latest time are all kept) and
  every run with a full-run (non-smoke) summary CSV. "Committed" means a full-run summary
  exists: those are the summaries git keeps; whether they are committed yet is not checked (the
  results root may be outside the repo). Exported so a caller can extend it:
  `store$prune(c(store$default_keep(), "<run key>"))`.
- **`prune(keep = default_keep(), dry_run = TRUE)`** -> `list(files, total_bytes, dry_run)`:
  `files` is the `list_files()` rows no kept run refers to, `total_bytes` their summed size.
  It messages the count and size. With `dry_run = FALSE` it deletes each file's index row and
  then the file (a crash in between leaves a file without a row, which is never reused).
  Run folders and summaries are never deleted: a pruned run still loads; rerunning it
  recomputes its units.
- **Errors**: `keep` must be a character vector of run keys (16 hex characters, may be
  empty); a key without a run folder stops, naming it (a typo would otherwise delete what it
  was meant to keep). `dry_run` must be TRUE or FALSE. `prune(dry_run = FALSE)` obeys the
  write guard.

## Work items

- [x] `list_files()`, `default_keep()`, `prune()` + `tests/testthat/test-store-prune.R`
- [x] Store header, TEMPLATE_DESIGN.md table, `CONTEXT.md` (prune, kept run); README does not
      mention clean-up
