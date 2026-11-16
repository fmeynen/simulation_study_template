box::use(R/report)

experiment_file <- file.path(repo_root, "experiments", "toy_two_arm.R")

# The settings() function of toy_two_arm, and its pipeline import, without running it.
toy_experiment <- function() {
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
    method = rep(c("welch_t", "wilcoxon"), 4L),
    n_replicates = 100L,
    bias = c(0.1, NA, 0.2, NA, 0.3, NA, 0.4, NA),
    type_i_error = c(0.05, 0.04, 0.06, 0.05, NA, NA, NA, NA),
    power = c(NA, NA, NA, NA, 0.3, 0.25, 0.6, 0.55)
  )
}

# load_results() -----------------------------------------------------------------------------

test_that("after a smoke run, load_results() gives the summary and the replicate rows", {
  local_results_root()
  toy <- toy_experiment()
  run <- suppressMessages(toy$pipeline$run_experiment(toy$settings(smoke = TRUE)))

  summary <- report$load_results("toy_two_arm", toy$settings(smoke = TRUE))
  expect_equal(summary, run$aggregation)

  replicates <- report$load_results("toy_two_arm", toy$settings(smoke = TRUE), level = "replicate")
  grid <- toy$settings(smoke = TRUE)$grid
  expect_identical(nrow(replicates), nrow(run$results))
  expect_identical(names(replicates), c(names(grid), setdiff(names(run$results), "scenario_id")))
  expect_identical(replicates[names(run$results)], run$results)
  expect_identical(replicates$n, grid$n[match(replicates$scenario_id, grid$scenario_id)])
})

test_that("load_results() stops when no run has these settings, and never loads a run with others", {
  local_results_root()
  toy <- toy_experiment()
  suppressMessages(toy$pipeline$run_experiment(toy$settings(smoke = TRUE)))
  other <- toy$settings(smoke = TRUE)
  other$B <- other$B + 1L

  first <- "Run experiments/toy_two_arm\\.R first"
  expect_error(report$load_results("toy_two_arm", other), first)
  expect_error(report$load_results("toy_two_arm", other, level = "replicate"), first)
  expect_error(report$load_results("toy_two_arm", toy$settings()), first)
})

test_that("load_results() stops when the settings belong to another experiment or the level is unknown", {
  toy <- toy_experiment()

  expect_error(report$load_results("other_experiment", toy$settings()), "toy_two_arm.*other_experiment")
  expect_error(report$load_results("toy_two_arm", toy$settings(), level = "unit"), "level")
})

test_that("load_results() reads the committed full-run summary of toy_two_arm", {
  withr::local_envvar(SIM_RESULTS_ROOT = "")
  toy <- toy_experiment()

  summary <- report$load_results("toy_two_arm", toy$settings())
  expect_identical(nrow(summary), nrow(toy$settings()$grid) * length(toy$settings()$methods))
  expect_true(all(summary$n_replicates == toy$settings()$B))
})

# table_metric() -----------------------------------------------------------------------------

test_that("table_metric() gives one row per scenario with a value and one column per method", {
  table <- report$table_metric(hand_summary(), "type_i_error")

  expect_s3_class(table, "data.frame")
  expect_identical(names(table), c("n", "effect", "distribution", "welch_t", "wilcoxon"))
  expect_identical(table$n, c(10, 20))
  expect_identical(table$effect, c(0, 0))
  expect_identical(table$welch_t, c(0.05, 0.06))
  expect_identical(table$wilcoxon, c(0.04, 0.05))
})

test_that("table_metric() keeps a scenario where only some methods have a value", {
  table <- report$table_metric(hand_summary(), "bias")

  expect_identical(table$n, c(10, 20, 10, 20))
  expect_identical(table$welch_t, c(0.1, 0.2, 0.3, 0.4))
  expect_identical(table$wilcoxon, rep(NA_real_, 4L))
})

test_that("table_metric() keeps the order of the methods as they first appear", {
  summary <- hand_summary()
  summary <- summary[c(2L, 1L, 4L, 3L, 6L, 5L, 8L, 7L), ]

  expect_identical(names(report$table_metric(summary, "power"))[4:5], c("wilcoxon", "welch_t"))
})

test_that("table_metric() and plot_metric() stop on a column that is not a metric, naming it", {
  expect_error(report$table_metric(hand_summary(), "mse"), "'mse'")
  expect_error(report$table_metric(hand_summary(), "n"), "'n'")
  expect_error(report$plot_metric(hand_summary(), "method"), "'method'")
  expect_error(report$table_metric(hand_summary()[setdiff(names(hand_summary()), "method")], "bias"), "method")
})

# plot_metric() and theme_report() -----------------------------------------------------------

test_that("plot_metric() plots the metric against n, one colour per method, without NA rows", {
  plot <- report$plot_metric(hand_summary(), "bias")

  expect_true(ggplot2::is_ggplot(plot))
  built <- ggplot2::ggplot_build(plot)
  points <- built$data[[2L]]
  expect_identical(nrow(points), 4L)
  expect_identical(sort(points$y), c(0.1, 0.2, 0.3, 0.4))
  expect_identical(plot$labels$y, "bias")
})

test_that("plot_metric() orders the methods in the legend as they first appear", {
  summary <- hand_summary()
  summary <- summary[c(2L, 1L, 4L, 3L, 6L, 5L, 8L, 7L), ]

  scale <- ggplot2::ggplot_build(report$plot_metric(summary, "type_i_error"))$plot$scales$get_scales("colour")
  expect_identical(scale$get_limits(), c("wilcoxon", "welch_t"))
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

# Renders reports/drafts/toy_two_arm.qmd from the repo root (as the README says) into a
# temporary folder; returns the HTML as one string.
render_draft <- function(args = character()) {
  quarto <- Sys.which("quarto")
  skip_if(!nzchar(quarto), "quarto is not on the PATH")
  out <- withr::local_tempdir()
  output <- withr::with_dir(
    repo_root,
    system2(
      quarto,
      c("render", "reports/drafts/toy_two_arm.qmd", "--output-dir", shQuote(out), args),
      stdout = TRUE, stderr = TRUE
    )
  )
  expect(is.null(attr(output, "status")), paste(c("quarto render failed:", output), collapse = "\n"))
  paste(readLines(file.path(out, "toy_two_arm.html"), warn = FALSE, encoding = "UTF-8"), collapse = "\n")
}

test_that("the draft report renders from the committed full-run summary", {
  skip_if_not_slow()
  withr::local_envvar(SIM_RESULTS_ROOT = "")

  html <- render_draft()
  expect_match(html, "Type I error", fixed = TRUE)
  expect_match(html, "B = 2000", fixed = TRUE)
  expect_no_match(html, "smoke run", fixed = TRUE)
})

test_that("the draft report renders from a smoke run's summary with -P smoke:true", {
  skip_if_not_slow()
  local_results_root()
  toy <- toy_experiment()
  suppressMessages(toy$pipeline$run_experiment(toy$settings(smoke = TRUE)))

  html <- render_draft(c("-P", "smoke:true"))
  expect_match(html, "smoke run", fixed = TRUE)
})
