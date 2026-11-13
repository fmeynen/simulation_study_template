# Slow tests (Monte Carlo checks) start with skip_if_not_slow(). They run only with the
# environment variable RUN_SLOW_TESTS=true.
skip_if_not_slow <- function() {
  skip_if_not(identical(Sys.getenv("RUN_SLOW_TESTS"), "true"), "slow test; set RUN_SLOW_TESTS=true to run")
}
