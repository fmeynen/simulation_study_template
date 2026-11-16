# Plan: a toy method that draws random numbers (follow-up of #21)

## Why

After #21, `run_method()` runs each replicate with its analysis RNG state, and the pipeline sends
those states with the task. No registered method draws, so no test checks that the pipeline sends
the right states: the generation states, the wrong scenario's states or the worker's own RNG would
all pass. A real toy method that draws closes that gap through the public path
(`run_experiment()`, serial and parallel), and shows template users what such a method looks like.

## What

- **Method `permutation`** (`R/methods/permutation/`): a two-sample permutation test of the mean
  difference. estimate = mean treatment - mean control (observed). p_value = (1 + number of
  permutations with |difference| >= |observed|) / (1 + n_permutations), two-sided; reject =
  p_value < alpha; converged TRUE, singular FALSE. Setting `n_permutations` (default 199L). Each
  permutation draws the treatment labels with `sample.int()`, so the draws come from the
  replicate's analysis substream. Stops when an arm is empty (a failure row). Version 1L.
- **Registry**: one line in `R/methods/__init__.R`.
- **Toy study**: `experiments/toy_two_arm.R` runs it too (question, run time comment);
  `helper-study.R` adds it to `study_methods` and names it as `study_drawing_method` (a registered
  method whose fit draws); README, the draft report's question and TEMPLATE_DESIGN.md's toy table
  list it; NEW_PROJECT.md lists its folder with the toy parts.
- **Golden fixture**: `make_golden("toy_two_arm", allowed = list(permutation = "*"))`; the
  commit lists the difference (a new method; the other methods' rows unchanged).
- **Committed full-run summary**: the run key changes (a new method in the versions), so a full
  run of `toy_two_arm` writes the new summary; the old one is removed. Ask before the run, with
  an estimate.

## Tests

- `test-pipeline.R` (generic, uses `study_drawing_method`): the rows of the drawing method equal
  `run_method()` on the scenario's data with the analysis states derived independently from the
  documented scheme (helper in `helper-rng.R`); they do not depend on B or scenario order; the
  caller's RNG state is unchanged.
- `test-parallel.R`: already compares serial and parallel rows for every method in
  `study_methods`, so it covers the drawing method once it is there.
- `test-toy.R`: permutation's estimate is the mean difference, the p-value is on the 1 / (1 +
  n_permutations) grid and near the exact one on a hand-built replicate, the rows depend only on the
  RNG states, an empty arm gives a failure row; the slow type I error test includes it.

## Out of scope

The duplicated per-replicate seed loop (BACKLOG.md).
