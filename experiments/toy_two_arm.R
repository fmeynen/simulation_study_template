# Experiment: toy_two_arm
# Question: how do Welch's t-test, the Wilcoxon rank-sum test, a Huber M-estimate of the shift
#   (iterative_fit) and a permutation test of the mean difference do on normal and skewed
#   (lognormal) data?
# Run time (measured 2026-11-16, Windows 11 laptop, 4 physical cores, R 4.6.1, empty store):
#   smoke 1 s (serial); full 2.3 min in parallel with default_n_cores() = 3 workers (with R
#   start-up). Serial not measured since permutation was added: about 4 min (2.6 min before, plus
#   about 3 ms per permutation replicate). A rerun that reuses every stored file takes a few
#   seconds.

box::use(R/scenarios, R/pipeline)

settings <- function(smoke = FALSE) {
  grid <- scenarios$bind_grids(
    scenarios$build_grid(n = c(10, 20, 50), effect = c(0, 0.5), distribution = c("normal", "lognormal")),
    scenarios$build_grid(n = 200, effect = 0, distribution = "lognormal")
  )
  if (smoke) grid <- grid[1:2, ]
  list(
    name = "toy_two_arm",
    grid = grid,
    B = if (smoke) 3L else 2000L,
    seed_base = 261113L,
    methods = c("welch_t", "wilcoxon", "iterative_fit", "permutation"),
    method_settings = list(iterative_fit = list(max_iterations = 50L)),
    alpha = 0.05,
    smoke = smoke,
    parallel = !smoke,
    n_cores = pipeline$default_n_cores()
  )
}

if (sys.nframe() == 0L) { # run only when executed as a script, not when sourced by a report or test
  pipeline$run_experiment(settings())
}
