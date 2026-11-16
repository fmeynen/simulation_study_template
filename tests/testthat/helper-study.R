# The study under test: the only study-specific values the generic tests use (pipeline, parallel,
# store clean-up, golden workflow, report, experiments, method contract). For a new study, change
# this file (NEW_PROJECT.md step 7); the generic tests then run on your generator, grid columns,
# methods and experiment. Tests of a study's own values (its methods' results, its experiment's
# settings) go in their own test files, which are deleted with the study.

box::use(R/scenarios)

# The main experiment: experiments/<study_experiment>.R. The tests also use its golden fixture,
# its committed full-run summary and its draft report reports/drafts/<study_experiment>.qmd.
study_experiment <- "toy_two_arm"

# A valid grid of 4 small, fast scenarios (each method takes well under a second on B = 3).
study_grid <- function() {
  scenarios$build_grid(n = c(5, 8), effect = c(0, 1), distribution = "normal")
}

# At least two registered methods. The first returns an estimate that changes with the draws.
# The second's spec sets `version = <n>L,` on a line of its own in R/methods/<name>/__init__.R
# (the pipeline test raises it in a copy of R/).
study_methods <- c("welch_t", "wilcoxon", "iterative_fit", "permutation")

# One of study_methods whose fit() draws random numbers, with an estimate or p_value that changes
# with the draws. The pipeline tests check that it draws from its replicate's analysis substream.
# NULL when no method of the study draws; those tests are then skipped.
study_drawing_method <- "permutation"

# method_settings for one of study_methods other than the first, which change its resolved
# settings.
study_override <- list(iterative_fit = list(max_iterations = 3L))
