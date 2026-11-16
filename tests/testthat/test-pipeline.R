# The study under test (study_grid(), study_methods, ...) is in helper-study.R.
box::use(R/pipeline, R/scenarios, R/methods, R/store, R/generate)

study_settings <- function(grid = study_grid(), B = 3L, seed_base = 123L, methods = study_methods[[1L]]) {
  list(
    name = "pipeline_test",
    grid = grid,
    B = B,
    seed_base = seed_base,
    methods = methods,
    method_settings = list(),
    alpha = 0.05
  )
}

# Runs quietly, saving to a fresh temporary results root that lasts for the calling test.
run_quietly <- function(settings, env = parent.frame()) {
  local_results_root(env)
  suppressMessages(pipeline$run_experiment(settings))
}

# The columns that depend on the draws (not on timing).
draw_columns <- c("scenario_id", "replicate", "method", "estimate", "se", "df", "p_value")

test_that("run_experiment() returns the result rows and the aggregation table", {
  run <- run_quietly(study_settings(B = 3L))

  expect_identical(names(run$results), names(methods$result_columns))
  expect_identical(nrow(run$results), 4L * 3L)
  expect_identical(run$aggregation$scenario_id, 1:4)
  expect_identical(run$aggregation$n_replicates, rep(3L, 4L))
})

test_that("the draws of replicate b of a scenario are the same whether B is 3 or 10", {
  small <- run_quietly(study_settings(B = 3L))$results
  large <- run_quietly(study_settings(B = 10L))$results

  large <- large[large$replicate <= 3L, draw_columns]
  rownames(large) <- NULL
  expect_identical(large, small[, draw_columns])
})

test_that("the draws of a scenario do not depend on the order in which scenarios are processed", {
  grid <- study_settings()$grid
  forward <- run_quietly(study_settings(grid = grid))$results
  backward <- run_quietly(study_settings(grid = grid[rev(seq_len(nrow(grid))), ]))$results

  backward <- backward[order(backward$scenario_id, backward$replicate), draw_columns]
  rownames(backward) <- NULL
  expect_identical(backward, forward[, draw_columns])
})

test_that("a method that draws gets substream b of its scenario's analysis stream", {
  skip_if(is.null(study_drawing_method), "no method of the study draws random numbers")
  settings <- study_settings(methods = study_drawing_method)
  rows <- run_quietly(settings)$results

  expected <- do.call(rbind, lapply(seq_len(nrow(settings$grid)), function(i) {
    scenario <- settings$grid[i, ]
    states <- function(stage) scheme_states(settings$seed_base, scenario$scenario_id, stage, settings$B)
    data <- generate$generate_scenario(scenario, settings$B, states("generation"))
    methods$run_method(study_drawing_method, data, list(), settings$alpha, rng_states = states("analysis"))
  }))
  rownames(expected) <- NULL
  expect_identical(rows[, draw_columns], expected[, draw_columns])
})

test_that("the draws of a method that draws do not depend on B or on the order of scenarios", {
  skip_if(is.null(study_drawing_method), "no method of the study draws random numbers")
  grid <- study_grid()
  small <- run_quietly(study_settings(B = 3L, methods = study_drawing_method))$results
  large <- run_quietly(study_settings(B = 5L, methods = study_drawing_method))$results
  reversed <- grid[rev(seq_len(nrow(grid))), ]
  backward <- run_quietly(study_settings(grid = reversed, methods = study_drawing_method))$results

  large <- large[large$replicate <= 3L, draw_columns]
  rownames(large) <- NULL
  expect_identical(large, small[, draw_columns])
  backward <- backward[order(backward$scenario_id, backward$replicate), draw_columns]
  rownames(backward) <- NULL
  expect_identical(backward, small[, draw_columns])
})

test_that("streams follow scenario_id: scenarios with the same values get different draws", {
  one <- study_grid()[1L, ]
  results <- run_quietly(study_settings(grid = scenarios$bind_grids(one, one)))$results

  expect_false(any(results$estimate[results$scenario_id == 1L] == results$estimate[results$scenario_id == 2L]))
})

test_that("the draws change with seed_base", {
  first <- run_quietly(study_settings(seed_base = 1L))$results
  second <- run_quietly(study_settings(seed_base = 2L))$results

  expect_false(any(first$estimate == second$estimate))
})

test_that("run_experiment() leaves the caller's RNG state unchanged, also with a method that draws", {
  withr::local_seed(5L)
  before <- .Random.seed

  run_quietly(study_settings(methods = c(study_methods[[1L]], study_drawing_method)))

  expect_identical(.Random.seed, before)
})

test_that("run_experiment() reports progress and ends with the aggregation table", {
  local_results_root()
  expect_message(pipeline$run_experiment(study_settings()), "type_i_error")
})

test_that("run_experiment() stops on missing or unknown settings and unregistered methods", {
  settings <- study_settings()

  expect_error(run_quietly(settings[setdiff(names(settings), "seed_base")]), "Missing setting.*'seed_base'")
  expect_error(run_quietly(c(settings, list(n_core = 2L))), "Unknown setting.*'n_core'")

  settings$methods <- c(study_methods[[1L]], "no_such_method")
  expect_error(run_quietly(settings), "'no_such_method'")

  settings <- study_settings()
  duplicate <- study_methods[[1L]]
  settings$methods <- rep(duplicate, 2L)
  expect_error(run_quietly(settings), paste0("Duplicate method.*'", duplicate, "'"))

  settings <- study_settings()
  settings$method_settings <- list(no_such_method = list())
  expect_error(run_quietly(settings), "method_settings.*'no_such_method'")
})

test_that("run_experiment() stops on an empty scenario grid", {
  settings <- study_settings(grid = study_grid()[FALSE, ])

  expect_error(run_quietly(settings), "scenario grid must have at least one row")
})

test_that("run_experiment() stops on a smoke setting that is not TRUE or FALSE", {
  for (smoke in list(NA, "yes", c(TRUE, FALSE), 1)) {
    expect_error(run_quietly(c(study_settings(), list(smoke = smoke))), "'smoke' must be TRUE or FALSE")
  }
})

# Saving the run ----------------------------------------------------------------------------

test_that("the handle points at the run folder and the summary under the results root", {
  root <- local_results_root()
  run <- suppressMessages(pipeline$run_experiment(study_settings()))

  expect_named(run, c("experiment", "run_key", "run_dir", "summary_csv", "summary_json", "results", "aggregation"))
  expect_identical(run$experiment, "pipeline_test")
  expect_match(run$run_key, "^[0-9a-f]{16}$")
  expect_identical(run$run_dir, file.path(root, "runs", "pipeline_test", run$run_key))
  expect_true(dir.exists(run$run_dir))
  expect_true(file.exists(run$summary_csv))
  expect_true(file.exists(run$summary_json))
  expect_identical(run$summary_csv, file.path(root, "summaries", "pipeline_test", paste0(run$run_key, ".csv")))
})

test_that("the progress messages name the run key and the run folder", {
  local_results_root()
  messages <- character()
  run <- withCallingHandlers(
    pipeline$run_experiment(study_settings()),
    message = function(m) {
      messages <<- c(messages, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )

  last <- messages[[length(messages)]]
  expect_match(last, run$run_key, fixed = TRUE)
  expect_match(last, run$run_dir, fixed = TRUE)
})

test_that("store$load_run() gives back the results, the aggregation and a manifest with the units", {
  settings <- study_settings()
  settings$methods <- study_methods[1:2]
  run <- run_quietly(settings)

  loaded <- store$load_run(run$experiment, run$run_key)
  expect_identical(loaded$combined$results, run$results)
  expect_identical(loaded$combined$grid, settings$grid)
  expect_identical(loaded$aggregation, run$aggregation)

  units <- loaded$manifest$units
  expect_named(
    units,
    c(
      "scenario_id", "method", "method_version", "status", "n_replicates", "n_failures", "time_seconds",
      "scenario_key", "unit_key", "unit_path"
    )
  )
  expect_match(units$scenario_key, "^[0-9a-f]{16}$")
  expect_match(units$unit_key, "^[0-9a-f]{16}$")
  expect_identical(units$unit_path, paste0("units/", units$method, "/", units$unit_key, ".rds"))
  expect_identical(length(unique(units$scenario_key)), 4L)
  expect_identical(nrow(units), 4L * 2L)
  expect_identical(unique(units[c("scenario_id", "method")]), units[c("scenario_id", "method")])
  expect_setequal(paste(units$scenario_id, units$method), paste(rep(1:4, each = 2L), study_methods[1:2]))
  expect_identical(units$status, rep("success", 8L))
  expect_identical(units$n_replicates, rep(3L, 8L))
  expect_identical(units$n_failures, rep(0L, 8L))
  expect_true(all(units$time_seconds >= 0))
})

test_that("the versions in the manifest hold the requested methods' versions and resolved settings only", {
  settings <- study_settings()
  settings$methods <- rev(study_methods[1:2])
  run <- run_quietly(settings)

  versions <- store$load_run(run$experiment, run$run_key)$manifest$versions
  expect_named(
    versions,
    c("methods", "generator", "data_schema", "results_schema", "convergence_status", "aggregation", "rng_scheme")
  )
  specs <- methods$registry()
  expected <- lapply(specs[rev(study_methods[1:2])], function(spec) {
    list(version = spec$version, settings = methods$resolve_settings(spec, list()))
  })
  names(expected) <- rev(study_methods[1:2])
  expect_identical(versions$methods, expected)
  expect_identical(versions$rng_scheme, pipeline$rng_scheme_version)
  expect_identical(store$run_key(settings, versions), run$run_key)
})

test_that("smoke and full settings give different run keys, and only smoke summaries get _smoke", {
  full <- run_quietly(c(study_settings(), list(smoke = FALSE)))
  smoke <- run_quietly(c(study_settings(), list(smoke = TRUE)))

  expect_false(identical(full$run_key, smoke$run_key))
  expect_identical(basename(smoke$summary_csv), paste0(smoke$run_key, "_smoke.csv"))
  expect_identical(basename(smoke$summary_json), paste0(smoke$run_key, "_smoke.json"))
  expect_identical(basename(full$summary_csv), paste0(full$run_key, ".csv"))
  expect_identical(store$load_run(smoke$experiment, smoke$run_key)$manifest$smoke, TRUE)
})

test_that("run_versions() gives the versions the pipeline put in the manifest and the run key", {
  settings <- study_settings()
  run <- run_quietly(settings)

  versions <- pipeline$run_versions(settings)
  expect_identical(versions, store$load_run(run$experiment, run$run_key)$manifest$versions)
  expect_identical(store$run_key(settings, versions), run$run_key)
})

test_that("run_versions() stops on a method that is not registered, naming it", {
  settings <- study_settings()
  settings$methods <- c(study_methods[[1L]], "no_such_method")

  expect_error(pipeline$run_versions(settings), "'no_such_method'")
})

test_that("a changed method default changes the run key without changing raw settings", {
  settings <- study_settings(methods = "permutation")
  original_key <- store$run_key(settings, pipeline$run_versions(settings))
  copy <- withr::local_tempdir()
  file.copy(file.path(repo_root, "R"), copy, recursive = TRUE)
  method_file <- file.path(copy, "R", "methods", "permutation", "__init__.R")
  code <- readLines(method_file)
  default_line <- "defaults = list(n_permutations = 199L),"
  expect_length(grep(default_line, code, fixed = TRUE), 1L)
  writeLines(sub(default_line, "defaults = list(n_permutations = 200L),", code, fixed = TRUE), method_file)
  settings_file <- withr::local_tempfile(fileext = ".rds")
  output_file <- withr::local_tempfile(fileext = ".rds")
  saveRDS(settings, settings_file)
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(
    c(
      paste0("options(box.path = '", normalizePath(copy, winslash = "/"), "')"),
      "box::use(R/pipeline, R/store)",
      paste0("settings <- readRDS('", normalizePath(settings_file, winslash = "/"), "')"),
      paste0(
        "saveRDS(list(run_key = store$run_key(settings, pipeline$run_versions(settings)), ",
        "settings = settings), '", normalizePath(output_file, winslash = "/", mustWork = FALSE), "')"
      )
    ),
    script
  )

  output <- withr::with_dir(
    repo_root,
    system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout = TRUE, stderr = TRUE)
  )

  expect_null(attr(output, "status"))
  changed <- readRDS(output_file)
  expect_identical(changed$settings, settings)
  expect_false(identical(changed$run_key, original_key))
})

test_that("run keys canonicalise method settings", {
  run_key <- function(settings) store$run_key(settings, pipeline$run_versions(settings))
  ordered <- study_settings(methods = "iterative_fit")
  ordered$method_settings <- list(iterative_fit = list(max_iterations = 3L, k = 2))
  reordered <- ordered
  reordered$method_settings <- list(iterative_fit = list(k = 2, max_iterations = 3L))
  defaults <- study_settings(methods = "iterative_fit")
  explicit_defaults <- defaults
  explicit_defaults$method_settings <- list(iterative_fit = methods$registry()$iterative_fit$defaults)

  expect_identical(run_key(ordered), run_key(reordered))
  expect_identical(run_key(defaults), run_key(explicit_defaults))
})

# Stored stages: reuse and resume ------------------------------------------------------------

two_method_settings <- function(name = "pipeline_test") {
  settings <- study_settings()
  settings$name <- name
  settings$methods <- study_methods[1:2]
  settings
}

# Runs the experiment and keeps its messages: list(run, messages, units).
run_logged <- function(settings) {
  messages <- character()
  run <- withCallingHandlers(
    pipeline$run_experiment(settings),
    message = function(m) {
      messages <<- c(messages, conditionMessage(m))
      invokeRestart("muffleMessage")
    }
  )
  list(run = run, messages = messages, units = store$load_run(run$experiment, run$run_key)$manifest$units)
}

computing <- function(messages, pattern = "") {
  grep(paste0("^store: computing .*", pattern), messages, value = TRUE)
}

timeless <- function(results) {
  results$time_seconds <- NULL
  results
}

test_that("a first run computes and stores every unit and the generated data of every scenario", {
  root <- local_results_root()
  first <- run_logged(two_method_settings())

  expect_identical(first$units$status, rep("success", 8L))
  expect_length(computing(first$messages, paste0("generated generated/", generate$name, "/")), 4L)
  expect_length(computing(first$messages, "unit units/"), 8L)
  expect_true(all(grepl("no index entry", computing(first$messages))))
  expect_true(all(file.exists(file.path(root, first$units$unit_path))))
  expect_length(list.files(file.path(root, "data", "generated", generate$name)), 4L)
})

test_that("rerunning recomputes nothing: every unit is skipped_existing and the results are the same", {
  local_results_root()
  first <- run_logged(two_method_settings())
  second <- run_logged(two_method_settings())

  expect_identical(second$units$status, rep("skipped_existing", 8L))
  expect_length(computing(second$messages), 0L)
  expect_identical(second$units$unit_key, first$units$unit_key)
  expect_identical(second$units$unit_path, first$units$unit_path)
  expect_identical(second$run$run_key, first$run$run_key)
  expect_identical(timeless(second$run$results), timeless(first$run$results))
  untimed <- function(aggregation) aggregation[setdiff(names(aggregation), "mean_time_seconds")]
  expect_identical(untimed(second$run$aggregation), untimed(first$run$aggregation))
})

test_that("changing one method's settings recomputes only its units and reuses the generated data", {
  local_results_root()
  first <- run_logged(two_method_settings())
  settings <- two_method_settings()
  overridden <- names(study_override)
  settings$methods <- c(study_methods[[1L]], overridden)
  run_logged(settings)
  settings$method_settings <- study_override
  changed <- run_logged(settings)

  expect_identical(changed$units$status[changed$units$method == study_methods[[1L]]], rep("skipped_existing", 4L))
  expect_identical(changed$units$status[changed$units$method == overridden], rep("success", 4L))
  expect_length(computing(changed$messages, "generated"), 0L)
  expect_identical(unique(changed$units$scenario_key), unique(first$units$scenario_key))
})

test_that("a deleted or changed unit file is recomputed with the reason; the others are reused", {
  root <- local_results_root()
  first <- run_logged(two_method_settings())
  deleted <- first$units$unit_path[[1L]]
  tampered <- first$units$unit_path[[2L]]
  unlink(file.path(root, deleted))
  saveRDS(data.frame(), file.path(root, tampered))

  second <- run_logged(two_method_settings())

  expect_identical(second$units$status, c("success", "success", rep("skipped_existing", 6L)))
  expect_length(computing(second$messages, paste0(deleted, " \\(file missing\\)")), 1L)
  expect_length(computing(second$messages, paste0(tampered, " \\(md5 mismatch\\)")), 1L)
  expect_length(computing(second$messages), 2L)
  expect_identical(timeless(second$run$results), timeless(first$run$results))
})

test_that("a deleted generated data file is recomputed only when a unit needs it", {
  root <- local_results_root()
  first <- run_logged(two_method_settings())
  unlink(list.files(file.path(root, "data", "generated", generate$name), full.names = TRUE))

  second <- run_logged(two_method_settings())
  expect_length(computing(second$messages), 0L)

  unlink(file.path(root, first$units$unit_path[[1L]]))
  third <- run_logged(two_method_settings())
  expect_length(computing(third$messages, "generated .*file missing"), 1L)
  expect_identical(timeless(third$run$results), timeless(first$run$results))
})

test_that("an interrupted run resumes and computes only the missing units", {
  local_results_root()
  interrupt_at_scenario_3 <- function(m) {
    if (grepl("scenario 3/4", conditionMessage(m), fixed = TRUE)) stop("interrupted")
    invokeRestart("muffleMessage")
  }
  expect_error(
    withCallingHandlers(pipeline$run_experiment(two_method_settings()), message = interrupt_at_scenario_3),
    "interrupted"
  )

  resumed <- run_logged(two_method_settings())

  done_first <- resumed$units$scenario_id %in% 1:2
  expect_identical(resumed$units$status[done_first], rep("skipped_existing", 4L))
  expect_identical(resumed$units$status[!done_first], rep("success", 4L))
  expect_length(computing(resumed$messages, "unit"), 4L)
  expect_length(computing(resumed$messages, "generated"), 2L)
})

test_that("two experiments with an identical scenario share its generated data and result units", {
  local_results_root()
  run_logged(two_method_settings(name = "first_experiment"))
  settings <- two_method_settings(name = "second_experiment")
  settings$grid <- settings$grid[1L, ]

  second <- run_logged(settings)

  expect_identical(second$units$status, rep("skipped_existing", 2L))
  expect_length(computing(second$messages), 0L)
})

test_that("bumping one method's version recomputes only that method's units", {
  root <- local_results_root()
  settings <- two_method_settings()
  first <- run_logged(settings)

  # A copy of R/ in which the second method's version is raised, run in a fresh R session on the
  # same root.
  bumped <- study_methods[[2L]]
  old_version <- methods$registry()[[bumped]]$version
  copy <- withr::local_tempdir()
  file.copy(file.path(repo_root, "R"), copy, recursive = TRUE)
  method_file <- file.path(copy, "R", "methods", bumped, "__init__.R")
  code <- readLines(method_file)
  version_line <- paste0("^(\\s*)version = ", old_version, "L,$")
  expect_length(grep(version_line, code), 1L)
  writeLines(sub(version_line, paste0("\\1version = ", old_version + 1L, "L,"), code), method_file)
  settings_file <- withr::local_tempfile(fileext = ".rds")
  units_file <- withr::local_tempfile(fileext = ".rds")
  saveRDS(settings, settings_file)
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(
    c(
      paste0("options(box.path = '", normalizePath(copy, winslash = "/"), "')"),
      "box::use(R/pipeline, R/store)",
      paste0("run <- pipeline$run_experiment(readRDS('", normalizePath(settings_file, winslash = "/"), "'))"),
      paste0(
        "saveRDS(store$load_run(run$experiment, run$run_key)$manifest$units, '",
        normalizePath(units_file, winslash = "/", mustWork = FALSE), "')"
      )
    ),
    script
  )

  output <- withr::with_dir(
    repo_root,
    system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout = TRUE, stderr = TRUE)
  )

  expect_null(attr(output, "status"))
  units <- readRDS(units_file)
  is_bumped <- units$method == bumped
  expect_identical(units$status[is_bumped], rep("success", 4L))
  expect_identical(units$method_version[is_bumped], rep(old_version + 1L, 4L))
  expect_identical(units$status[!is_bumped], rep("skipped_existing", 4L))
  expect_identical(units$unit_key[!is_bumped], first$units$unit_key[first$units$method == study_methods[[1L]]])
  expect_length(computing(output, paste0("unit units/", bumped, "/")), 4L)
  expect_length(computing(output, "generated"), 0L)
  expect_length(computing(output), 4L)
})
