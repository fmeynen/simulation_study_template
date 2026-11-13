# New project checklist

1. Create the repo from the template; rename `simulation_study_template.Rproj`; set the title in
   `README.md`.
2. `renv::restore()`; run the tests (all pass on the toy study).
3. Write the first `CONTEXT.md` terms.
4. Replace `R/generate/` with your data-generating model; adjust `R/scenarios/` columns.
5. Add your first real method under `R/methods/`; make the contract test pass.
6. Add your first experiment under `experiments/`; make its golden fixture.
7. Delete the toy parts: `R/methods/welch_t/`, `wilcoxon/`, `iterative_fit/` (unless used),
   `experiments/toy_two_arm.R`, `tests/testthat/fixtures/golden_toy_two_arm.rds`,
   `tests/testthat/test-golden-toy_two_arm.R`, and the toy section of the README.
8. Update `CLAUDE.md` section 1 and the module map.
