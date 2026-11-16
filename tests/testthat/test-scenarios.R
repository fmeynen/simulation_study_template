box::use(R/scenarios)

test_that("build_grid() expands every combination of the values and numbers the scenarios", {
  grid <- scenarios$build_grid(n = c(10, 20), effect = c(0, 0.5, 1), distribution = "normal")

  expect_identical(names(grid), c("scenario_id", "n", "effect", "distribution"))
  expect_identical(grid$scenario_id, 1:6)
  expect_identical(grid$n, rep(c(10L, 20L), times = 3L))
  expect_identical(grid$effect, rep(c(0, 0.5, 1), each = 2L))
  expect_identical(grid$distribution, rep("normal", 6L))
})

test_that("bind_grids() keeps the scenario_ids of the earlier grids when a grid is appended", {
  first <- scenarios$build_grid(n = c(10, 20), effect = c(0, 0.5), distribution = "normal")
  extra <- scenarios$build_grid(n = 200, effect = 0, distribution = "lognormal")

  bound <- scenarios$bind_grids(first, extra)

  expect_identical(bound$scenario_id, 1:5)
  expect_identical(bound[1:4, ], first)
  expect_identical(bound$n[5], 200L)
  expect_identical(bound$distribution[5], "lognormal")
})

test_that("bind_grids() stops when the grids have different columns", {
  first <- scenarios$build_grid(n = 10, effect = 0, distribution = "normal")
  other <- first[, c("scenario_id", "n", "effect")]

  expect_error(scenarios$bind_grids(first, other), "different columns")
})

test_that("bind_grids() stops when called without grids", {
  expect_error(scenarios$bind_grids(), "needs at least one grid")
})

test_that("bind_grids() stops on a grid whose scenario_ids are not 1..k, which binding would renumber", {
  first <- scenarios$build_grid(n = c(10, 20, 50), effect = 0, distribution = "normal")
  extra <- scenarios$build_grid(n = 200, effect = 0, distribution = "lognormal")

  expect_error(scenarios$bind_grids(first[c(1L, 3L), ], extra), "grid 1.*1..k")
})

test_that("validate_grid() accepts a built grid and returns it", {
  grid <- scenarios$build_grid(n = 10, effect = c(0, 1), distribution = c("normal", "lognormal"))

  expect_identical(scenarios$validate_grid(grid), grid)
})

test_that("validate_grid() stops on an empty grid", {
  grid <- scenarios$build_grid(n = 10, effect = 0, distribution = "normal")[FALSE, ]

  expect_error(scenarios$validate_grid(grid), "scenario grid must have at least one row")
})

test_that("validate_grid() stops on values of the wrong type, naming the column and the type", {
  expect_error(scenarios$build_grid(n = 10.5, effect = 0, distribution = "normal"), "'n'.*positive whole number")
  expect_error(scenarios$build_grid(n = 0, effect = 0, distribution = "normal"), "'n'.*positive whole number")
  expect_error(scenarios$build_grid(n = 10, effect = "0", distribution = "normal"), "'effect'.*finite number")
  expect_error(scenarios$build_grid(n = 10, effect = Inf, distribution = "normal"), "'effect'.*finite number")
  expect_error(scenarios$build_grid(n = 10, effect = 0, distribution = "cauchy"), "'distribution'.*'cauchy'")

  grid <- scenarios$build_grid(n = 10, effect = c(0, 1), distribution = "normal")
  grid$scenario_id <- c(1L, 1L)
  expect_error(scenarios$validate_grid(grid), "scenario_id")
})

test_that("validate_grid() stops on missing and unknown columns, naming them", {
  expect_error(scenarios$build_grid(n = 10, distribution = "normal"), "Missing column.*'effect'")
  expect_error(scenarios$build_grid(n = 10, efect = 0, distribution = "normal"), "Unknown column.*'efect'")

  grid <- scenarios$build_grid(n = 10, effect = 0, distribution = "normal")
  expect_error(scenarios$validate_grid(grid[, -1L]), "Missing column.*'scenario_id'")
})

test_that("validate_grid() stops on a renamed value and names the value to use instead", {
  expect_error(
    scenarios$build_grid(n = 10, effect = 0, distribution = "gaussian"),
    "'gaussian'.*renamed.*'normal'"
  )
})
