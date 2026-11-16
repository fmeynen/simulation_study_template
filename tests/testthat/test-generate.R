box::use(R/generate, R/scenarios)

toy_scenario <- function(n = 5, effect = 0, distribution = "normal") {
  scenarios$build_grid(n = n, effect = effect, distribution = distribution)[1L, ]
}

test_that("generate_scenario() returns the fixed columns in long format, n rows per arm and replicate", {
  data <- generate$generate_scenario(toy_scenario(n = 5), B = 3L, rng_states = lecuyer_states(1L, 3L))

  expect_identical(names(data), c("scenario_id", "replicate", "arm", "y"))
  expect_identical(nrow(data), 30L)
  expect_identical(data$scenario_id, rep(1L, 30L))
  expect_identical(as.vector(table(data$replicate, data$arm)), rep(5L, 6L))
  expect_type(data$y, "double")
})

test_that("the draws of replicate b depend only on its RNG state, not on B", {
  states <- lecuyer_states(7L, 10L)

  small <- generate$generate_scenario(toy_scenario(), B = 3L, rng_states = states[1:3])
  large <- generate$generate_scenario(toy_scenario(), B = 10L, rng_states = states)

  expect_identical(large[large$replicate <= 3L, ], small)
})

test_that("effect shifts the treatment arm and leaves the control arm unchanged", {
  for (distribution in c("normal", "lognormal")) {
    states <- lecuyer_states(3L, 2L)
    null <- generate$generate_scenario(toy_scenario(effect = 0, distribution = distribution), 2L, states)
    shifted <- generate$generate_scenario(toy_scenario(effect = 1.5, distribution = distribution), 2L, states)

    control <- null$arm == "control"
    expect_identical(shifted$y[control], null$y[control])
    expect_equal(shifted$y[!control] - null$y[!control], rep(1.5, sum(!control)))
  }
})

test_that("lognormal draws are positive under the null", {
  data <- generate$generate_scenario(toy_scenario(n = 50, distribution = "lognormal"), 2L, lecuyer_states(4L, 2L))

  expect_true(all(data$y > 0))
})

test_that("generate_scenario() leaves the caller's RNG state unchanged", {
  withr::local_seed(11L)
  before <- .Random.seed

  generate$generate_scenario(toy_scenario(), B = 2L, rng_states = lecuyer_states(1L, 2L))

  expect_identical(.Random.seed, before)
})

test_that("generate_scenario() stops when the number of RNG states is not B", {
  expect_error(
    generate$generate_scenario(toy_scenario(), B = 3L, rng_states = lecuyer_states(1L, 2L)),
    "one RNG state per replicate"
  )
})

test_that("generate exports an integer generator version and data schema version", {
  expect_type(generate$version, "integer")
  expect_length(generate$version, 1L)
  expect_type(generate$data_schema_version, "integer")
  expect_length(generate$data_schema_version, 1L)
})

test_that("generate exports its name, a folder-safe string", {
  expect_identical(generate$name, "toy")
})
