experiment_file <- file.path(repo_root, "experiments", "toy_two_arm.R")

test_that("sourcing an experiment defines settings() and does not run it", {
  env <- new.env()

  expect_no_message(source(experiment_file, local = env))
  expect_type(env$settings, "closure")
})

test_that("settings(smoke = TRUE) is a small version of settings()", {
  env <- new.env()
  source(experiment_file, local = env)
  full <- env$settings()
  smoke <- env$settings(smoke = TRUE)

  expect_identical(smoke$name, full$name)
  expect_lt(nrow(smoke$grid), nrow(full$grid))
  expect_lt(smoke$B, full$B)
  expect_identical(smoke$grid, full$grid[seq_len(nrow(smoke$grid)), ])
})

test_that("an experiment run as a script with smoke settings reports the aggregation table", {
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(
    c(
      "source('experiments/toy_two_arm.R')",
      "run <- pipeline$run_experiment(settings(smoke = TRUE))",
      "cat('aggregation rows:', nrow(run$aggregation), '\\n')"
    ),
    script
  )

  output <- withr::with_dir(
    repo_root,
    system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout = TRUE, stderr = TRUE)
  )

  expect_null(attr(output, "status"))
  expect_true(any(grepl("type_i_error", output, fixed = TRUE)))
  expect_true(any(grepl("aggregation rows: 6", output, fixed = TRUE)))
})

test_that("toy_two_arm runs welch_t, wilcoxon and iterative_fit", {
  env <- new.env()
  source(experiment_file, local = env)

  expect_identical(env$settings()$methods, c("welch_t", "wilcoxon", "iterative_fit"))
})
