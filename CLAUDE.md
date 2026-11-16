# CLAUDE.md

## 1. What this repo is

A template for R simulation studies, built from box modules under `R/`. Status: built; the toy
study `toy_two_arm` runs end to end (design: `TEMPLATE_DESIGN.md`). Each module's interface is the
header of its `__init__.R`; read the header, not the code, to use a module.

| Module | Does |
|---|---|
| `R/scenarios/` | Builds and validates the scenario grid |
| `R/generate/` | Generates the data of one scenario |
| `R/methods/` | The method contract, registry and `run_method()`; one sub-folder per method |
| `R/pipeline/` | Runs an experiment: generate, analyse, aggregate, save; serial or on a PSOCK cluster |
| `R/aggregate/` | Performance metrics per scenario x method |
| `R/store/` | Stored files, keys, the SQLite index, run folders, summaries, clean-up |
| `R/report/` | Loads stored results for reports; tables and plots |

Test-only modules: `tests/testthat/fixtures/golden.R` (the golden workflow). The study-specific
values of the generic tests are in `tests/testthat/helper-study.R`.

## 2. Commands

Run from the repo root.

- Fast tests (about 1 min): `Rscript tests/testthat.R`
- All tests: `RUN_SLOW_TESTS=true Rscript tests/testthat.R` (a slow test starts with
  `skip_if_not_slow()`)
- Run an experiment: `Rscript experiments/<name>.R`
- Smoke run: put `source("experiments/<name>.R")` and
  `pipeline$run_experiment(settings(smoke = TRUE))` in a script file; run it with `Rscript`
- Render a report: `quarto render reports/drafts/<name>.qmd` (add `-P smoke:true` after a smoke
  run); from the repo root only
- Lint: `Rscript -e "for (d in c('R', 'experiments', 'tests')) print(lintr::lint_dir(d))"`
- Style: `Rscript -e "styler::style_dir()"` (it puts spaces around `/` inside `box::use()`; undo
  that, see `BACKLOG.md`)
- Packages: `Rscript -e "renv::status()"`

## 3. Windows notes

- `Rscript -e` with multi-line code crashes on this R build: put the code in a file.
- When `.Rprofile`/renv hangs at startup, use `Rscript --no-init-file` with `R_LIBS` set.
- `|` inside `-e` is treated as a pipe by the shell.

## 4. Rules

- Use modules only through their exports; add an export only with a header update.
- Bump a method's `version` when its results change; never regenerate golden fixtures to make a
  test pass.
- New code must be lint-clean; run the test suite before saying a change is done.
- Before a smoke or full run, estimate its run time and ask.
- Reports never compute; they load stored results.
- Delete replaced code; don't add `deprecated/` folders.
- Use `CONTEXT.md` terms; add a term there when you introduce one.
- Larger changes start with a plan in `plans/YYYY-MM-DD-topic.md`.

## 5. Where things go

- New method: `R/methods/<name>/` + one registry line in `R/methods/__init__.R`; the contract test
  must pass.
- New question: `experiments/<name>.R` + `tests/testthat/test-golden-<name>.R` + a fixture made
  with `make_golden("<name>")` (`tests/testthat/fixtures/golden.R`).
- New report: `reports/drafts/<name>.qmd`, loading results only with `report$load_results()`.
- Tests: generic tests take study-specific values (grid, methods, experiment) from
  `tests/testthat/helper-study.R`, never by name; tests of the toy study go in
  `tests/testthat/test-toy.R`.
- External code: `reference/<source>/`, unchanged, with a `DIFFERENCES.md`.

## Agent skills

### Issue tracker

Issues are tracked in GitHub Issues (fmeynen/simulation_study_template) via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default five-role vocabulary (needs-triage, needs-info, ready-for-agent, ready-for-human, wontfix). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `CONTEXT.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.
