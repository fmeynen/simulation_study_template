box::use(R/store)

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
  expect_true(smoke$smoke)
  expect_false(full$smoke)
})

test_that("an experiment run as a script with smoke settings reports the aggregation table and saves the run", {
  root <- local_results_root()
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(
    c(
      "source('experiments/toy_two_arm.R')",
      "run <- pipeline$run_experiment(settings(smoke = TRUE))",
      "cat('aggregation rows:', nrow(run$aggregation), '\n')"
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

  run_dirs <- list.dirs(file.path(root, "runs", "toy_two_arm"), recursive = FALSE)
  expect_length(run_dirs, 1L)
  key <- basename(run_dirs)
  summaries <- list.files(file.path(root, "summaries", "toy_two_arm"))
  expect_setequal(summaries, paste0(key, c("_smoke.csv", "_smoke.json")))
})

test_that("a run with full settings (B and grid shrunk) gets a summary without _smoke and its own key", {
  root <- local_results_root()
  env <- new.env()
  source(experiment_file, local = env)
  settings <- env$settings()
  settings$B <- 2L
  settings$grid <- settings$grid[1L, ]

  run <- suppressMessages(env$pipeline$run_experiment(settings))

  expect_identical(basename(run$summary_csv), paste0(run$run_key, ".csv"))
  expect_identical(basename(run$summary_json), paste0(run$run_key, ".json"))
  expect_identical(run$summary_csv, file.path(root, "summaries", "toy_two_arm", paste0(run$run_key, ".csv")))
  versions <- store$load_run(run$experiment, run$run_key)$manifest$versions
  expect_false(identical(store$run_key(env$settings(smoke = TRUE), versions), run$run_key))
})

test_that("toy_two_arm runs welch_t, wilcoxon and iterative_fit", {
  env <- new.env()
  source(experiment_file, local = env)

  expect_identical(env$settings()$methods, c("welch_t", "wilcoxon", "iterative_fit"))
})

test_that("rerunning the smoke experiment recomputes nothing: every unit is skipped_existing", {
  local_results_root()
  env <- new.env()
  source(experiment_file, local = env)
  suppressMessages(env$pipeline$run_experiment(env$settings(smoke = TRUE)))

  messages <- character()
  run <- withCallingHandlers(
    env$pipeline$run_experiment(env$settings(smoke = TRUE)),
    message = function(m) {
      messages <<- c(messages, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )

  units <- store$load_run(run$experiment, run$run_key)$manifest$units
  expect_identical(units$status, rep("skipped_existing", nrow(units)))
  expect_false(any(grepl("^store: computing", messages)))
})
