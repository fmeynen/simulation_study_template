# Run from the repo root: Rscript tests/testthat.R
# Slow tests run only with the environment variable RUN_SLOW_TESTS=true.
library(testthat)
test_dir("tests/testthat", stop_on_failure = TRUE)
