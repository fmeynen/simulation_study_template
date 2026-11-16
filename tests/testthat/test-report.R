box::use(R/report)

experiment_file <- file.path(repo_root, "experiments", paste0(study_experiment, ".R"))

# The settings() function of the study experiment (helper-study.R), and its pipeline import,
# without running it.
experiment_env <- function() {
  env <- new.env()
  source(experiment_file, local = env)
  env
}

# A hand-built summary: two scenarios with effect 0, two with effect 0.5, two methods.
hand_summary <- function() {
  grid <- data.frame(
    scenario_id = rep(1:4, each = 2L),
    n = rep(c(10, 20, 10, 20), each = 2L),
    effect = rep(c(0, 0, 0.5, 0.5), each = 2L),
    distribution = "normal"
  )
  cbind(
    grid,
    method = rep(c("method_a", "method_b"), 4L),
    n_replicates = 100L,
    bias = c(0.1, NA, 0.2, NA, 0.3, NA, 0.4, NA),
    type_i_error = c(0.05, 0.04, 0.06, 0.05, NA, NA, NA, NA),
    power = c(NA, NA, NA, NA, 0.3, 0.25, 0.6, 0.55)
  )
}

# load_results() -----------------------------------------------------------------------------

test_that("after a smoke run, load_results() gives the summary and the replicate rows", {
  local_results_root()
  experiment <- experiment_env()
  run <- suppressMessages(experiment$pipeline$run_experiment(experiment$settings(smoke = TRUE)))

  summary <- report$load_results(study_experiment, experiment$settings(smoke = TRUE))
  expect_equal(summary, run$aggregation)

  replicates <- report$load_results(study_experiment, experiment$settings(smoke = TRUE), level = "replicate")
  grid <- experiment$settings(smoke = TRUE)$grid
  expect_identical(nrow(replicates), nrow(run$results))
  expect_identical(names(replicates), c(names(grid), setdiff(names(run$results), "scenario_id")))
  expect_identical(replicates[names(run$results)], run$results)
  expect_identical(replicates$n, grid$n[match(replicates$scenario_id, grid$scenario_id)])
})

test_that("load_results() stops when no run has these settings, and never loads a run with others", {
  local_results_root()
  experiment <- experiment_env()
  suppressMessages(experiment$pipeline$run_experiment(experiment$settings(smoke = TRUE)))
  other <- experiment$settings(smoke = TRUE)
  other$B <- other$B + 1L

  first <- paste0("Run experiments/", study_experiment, "\\.R first")
  expect_error(report$load_results(study_experiment, other), first)
  expect_error(report$load_results(study_experiment, other, level = "replicate"), first)
  expect_error(report$load_results(study_experiment, experiment$settings()), first)
})

test_that("load_results() stops when the settings belong to another experiment or the level is unknown", {
  experiment <- experiment_env()

  expect_error(
    report$load_results("other_experiment", experiment$settings()),
    paste0(study_experiment, ".*other_experiment")
  )
  expect_error(report$load_results(study_experiment, experiment$settings(), level = "unit"), "level")
})

test_that("load_results() reads the committed full-run summary of the study experiment", {
  withr::local_envvar(SIM_RESULTS_ROOT = "")
  experiment <- experiment_env()

  summary <- report$load_results(study_experiment, experiment$settings())
  expect_identical(nrow(summary), nrow(experiment$settings()$grid) * length(experiment$settings()$methods))
  expect_true(all(summary$n_replicates == experiment$settings()$B))
})

# table_metric() -----------------------------------------------------------------------------

test_that("table_metric() gives one row per scenario with a value and one column per method", {
  table <- report$table_metric(hand_summary(), "type_i_error")

  expect_s3_class(table, "data.frame")
  expect_identical(names(table), c("n", "effect", "distribution", "method_a", "method_b"))
  expect_identical(table$n, c(10, 20))
  expect_identical(table$effect, c(0, 0))
  expect_identical(table$method_a, c(0.05, 0.06))
  expect_identical(table$method_b, c(0.04, 0.05))
})

test_that("table_metric() keeps a scenario where only some methods have a value", {
  table <- report$table_metric(hand_summary(), "bias")

  expect_identical(table$n, c(10, 20, 10, 20))
  expect_identical(table$method_a, c(0.1, 0.2, 0.3, 0.4))
  expect_identical(table$method_b, rep(NA_real_, 4L))
})

test_that("table_metric() keeps the order of the methods as they first appear", {
  summary <- hand_summary()
  summary <- summary[c(2L, 1L, 4L, 3L, 6L, 5L, 8L, 7L), ]

  expect_identical(names(report$table_metric(summary, "power"))[4:5], c("method_b", "method_a"))
})

test_that("table_metric() and plot_metric() stop on a column that is not a metric, naming it", {
  expect_error(report$table_metric(hand_summary(), "mse"), "'mse'")
  expect_error(report$table_metric(hand_summary(), "n"), "'n'")
  expect_error(report$plot_metric(hand_summary(), "method"), "'method'")
  expect_error(report$table_metric(hand_summary()[setdiff(names(hand_summary()), "method")], "bias"), "method")
})

# plot_metric() and theme_report() -----------------------------------------------------------

test_that("plot_metric() maps methods to colour, shape and line type without NA rows", {
  plot <- report$plot_metric(hand_summary(), "power")

  expect_true(ggplot2::is_ggplot(plot))
  built <- ggplot2::ggplot_build(plot)
  points <- built$data[[2L]]
  expect_identical(nrow(points), 4L)
  expect_identical(sort(points$y), c(0.25, 0.3, 0.55, 0.6))
  expect_identical(length(unique(points$colour)), 2L)
  expect_identical(length(unique(points$shape)), 2L)
  expect_identical(length(unique(built$data[[1L]]$linetype)), 2L)
  expect_identical(plot$labels$y, "power")
})

test_that("plot_metric() orders the methods in the legend as they first appear", {
  summary <- hand_summary()
  summary <- summary[c(2L, 1L, 4L, 3L, 6L, 5L, 8L, 7L), ]

  scales <- ggplot2::ggplot_build(report$plot_metric(summary, "type_i_error"))$plot$scales
  expect_identical(scales$get_scales("colour")$get_limits(), c("method_b", "method_a"))
  expect_identical(scales$get_scales("shape")$get_limits(), c("method_b", "method_a"))
  expect_identical(scales$get_scales("linetype")$get_limits(), c("method_b", "method_a"))
})

test_that("plot_metric() facets by the other scenario columns that vary among the rows with a value", {
  # type_i_error has values only for effect 0, so there is nothing to facet by.
  expect_identical(nrow(ggplot2::ggplot_build(report$plot_metric(hand_summary(), "type_i_error"))$layout$layout), 1L)
  # bias has values for effect 0 and 0.5: one panel each.
  expect_identical(nrow(ggplot2::ggplot_build(report$plot_metric(hand_summary(), "bias"))$layout$layout), 2L)
})

test_that("plot_metric() takes another scenario column as x and stops on one that is not", {
  plot <- report$plot_metric(hand_summary(), "bias", x = "effect")
  expect_identical(plot$labels$x, "effect")

  expect_error(report$plot_metric(hand_summary(), "bias", x = "method"), "'method'")
})

test_that("plot_metric() stops when the metric has no value", {
  summary <- hand_summary()
  summary$bias <- NA_real_

  expect_error(report$plot_metric(summary, "bias"), "no value")
})

test_that("theme_report() is a ggplot theme and plot_metric() uses it", {
  expect_true(ggplot2::is_theme(report$theme_report()))
  plot <- report$plot_metric(hand_summary(), "bias")
  expect_identical(plot$theme$legend.position, report$theme_report()$legend.position)
})

# The draft report ---------------------------------------------------------------------------

# Renders reports/drafts/<study experiment>.qmd from the repo root (as the README says) into a
# temporary folder; returns the HTML as one string.
render_draft <- function(args = character()) {
  quarto <- Sys.which("quarto")
  skip_if(!nzchar(quarto), "quarto is not on the PATH")
  out <- withr::local_tempdir()
  output <- withr::with_dir(
    repo_root,
    system2(
      quarto,
      c("render", paste0("reports/drafts/", study_experiment, ".qmd"), "--output-dir", shQuote(out), args),
      stdout = TRUE, stderr = TRUE
    )
  )
  expect(is.null(attr(output, "status")), paste(c("quarto render failed:", output), collapse = "\n"))
  html_file <- file.path(out, paste0(study_experiment, ".html"))
  paste(readLines(html_file, warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}

test_that("the draft report renders from the committed full-run summary", {
  skip_if_not_slow()
  withr::local_envvar(SIM_RESULTS_ROOT = "")

  html <- render_draft()
  expect_match(html, paste("B =", experiment_env()$settings()$B), fixed = TRUE)
  expect_no_match(html, "smoke run", fixed = TRUE)
})

test_that("the draft report renders from a smoke run's summary with -P smoke:true", {
  skip_if_not_slow()
  local_results_root()
  experiment <- experiment_env()
  suppressMessages(experiment$pipeline$run_experiment(experiment$settings(smoke = TRUE)))

  html <- render_draft(c("-P", "smoke:true"))
  expect_match(html, "smoke run", fixed = TRUE)
})
