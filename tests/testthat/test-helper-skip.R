test_that("skip_if_not_slow() skips unless RUN_SLOW_TESTS is true", {
  withr::local_envvar(RUN_SLOW_TESTS = NA)
  expect_condition(skip_if_not_slow(), class = "skip")

  withr::local_envvar(RUN_SLOW_TESTS = "false")
  expect_condition(skip_if_not_slow(), class = "skip")

  withr::local_envvar(RUN_SLOW_TESTS = "true")
  expect_no_condition(skip_if_not_slow())
})
