# Experiment: toy_two_arm
# Question: how does Welch's t-test do on normal and skewed (lognormal) data? (The wilcoxon and
#   iterative_fit methods join in issue #4.)
# Expected run time: smoke ~1 s; full ~1 min on a Windows laptop (serial).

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
    methods = "welch_t",
    method_settings = list(),
    alpha = 0.05
  )
}

if (sys.nframe() == 0L) { # run only when executed as a script, not when sourced by a report or test
  pipeline$run_experiment(settings())
}
