# New project checklist

Steps 1-3 keep the toy study, and the tests pass after each one. Steps 4-7 replace the toy study
with yours: the tests fail in between and pass again after step 7. Step 8 updates the docs.

1. Create the repo from the template; rename `simulation_study_template.Rproj`; set the title in
   `README.md`.
2. `Rscript -e "renv::restore()"`; run the tests, `Rscript tests/testthat.R` (all pass on the toy
   study).
3. Write the first `CONTEXT.md` terms of your study.
4. Your model: replace `R/generate/toy.R` with your data-generating model (set `name` and the
   model in the header of `R/generate/__init__.R`), and set your scenario columns in
   `R/scenarios/columns.R` (and the "Grid columns" in the header of `R/scenarios/__init__.R`;
   keep `effect`, the true effect, which `R/aggregate/` uses). Rewrite
   `tests/testthat/test-generate.R` and `tests/testthat/test-scenarios.R` for them.
5. Your first method: a folder `R/methods/<name>/` exporting `spec`, plus one line in
   `registry()` in `R/methods/__init__.R`; the contract test
   (`tests/testthat/test-method-contract.R`) checks every registered method.
6. Delete the toy parts:
   - `R/generate/toy.R`, if step 4 did not replace it, and the toy wording in the headers of
     `R/generate/__init__.R` (`name <- "toy"`, "Model (toy study)") and `R/scenarios/__init__.R`
     ("Grid columns (toy study ...)");
   - `R/methods/welch_t/`, `R/methods/wilcoxon/`, `R/methods/iterative_fit/`,
     `R/methods/permutation/` (unless you keep one), and their lines in the `box::use()` and in `registry()` of `R/methods/__init__.R`;
   - `experiments/toy_two_arm.R`;
   - `reports/drafts/toy_two_arm.qmd`;
   - `results/summaries/toy_two_arm/`;
   - `tests/testthat/test-toy.R`, `tests/testthat/test-golden-toy_two_arm.R` and
     `tests/testthat/fixtures/golden_toy_two_arm.rds`;
   - the toy section of `README.md` ("The study", the `toy_two_arm` row of "Experiments" and the
     toy commands), and the toy examples in `CONTEXT.md` (**Scenario**, **Scenario columns**).
   If you ran the toy study locally, `results/runs/toy_two_arm/` and the toy's stored files are
   local only: delete the run folder, then `store$prune(dry_run = FALSE)` deletes its files.
7. Your first experiment, `experiments/<name>.R` (copy the shape of the toy experiment), and:
   - in `tests/testthat/helper-study.R`, set `study_experiment` to `<name>`, `study_grid()` to a
     small grid of your columns, `study_methods` to your registered methods (at least two),
     `study_override` to a setting of one of them and `study_drawing_method` to one that draws
     random numbers (NULL if none does);
   - its golden test `tests/testthat/test-golden-<name>.R` and fixture, made with
     `make_golden("<name>")` (`tests/testthat/fixtures/golden.R`);
   - a full run, `Rscript experiments/<name>.R`; commit its summary
     `results/summaries/<name>/<run key>.csv` + `.json`;
   - its draft report `reports/drafts/<name>.qmd` (copy the shape of the toy draft; it must print
     `B = <B>` and say "smoke run" after a smoke run, which the slow report tests check).
   Then run all tests: `RUN_SLOW_TESTS=true Rscript tests/testthat.R`.
8. Update `CLAUDE.md` section 1 and the module map, the README (the study, the experiments with
   their measured run times) and the run times in the experiment's header.
