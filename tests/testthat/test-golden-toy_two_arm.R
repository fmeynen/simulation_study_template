# Golden test of toy_two_arm: its result rows on two scenarios with B = 2 match the fixture.
# When this fails, follow the golden workflow in tests/testthat/fixtures/golden.R; never
# regenerate the fixture to make the test pass.

box::use(tests/testthat/fixtures/golden)

test_that("toy_two_arm matches its golden fixture", {
  expect_no_error(golden$compare_golden("toy_two_arm"))
})
