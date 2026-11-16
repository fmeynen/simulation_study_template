# The golden workflow (TEMPLATE_DESIGN.md Section 8): compare_golden() and make_golden(), tested
# with a golden run changed by hand and a temporary fixture.

box::use(tests/testthat/fixtures/golden)

run <- golden$golden_run("toy_two_arm")

temp_fixture <- function(env = parent.frame()) {
  withr::local_tempfile(fileext = ".rds", .local_envir = env)
}

make_quietly <- function(...) suppressMessages(golden$make_golden(...))

compare <- function(current, fixture, allowed = list()) {
  golden$compare_golden("toy_two_arm", allowed = allowed, current = current, fixture = fixture)
}

test_that("a golden run uses a temporary store and leaves the current store alone", {
  root <- local_results_root()

  golden$golden_run("toy_two_arm")

  expect_length(list.files(root, recursive = TRUE, all.files = TRUE), 0L)
  expect_identical(Sys.getenv("SIM_RESULTS_ROOT"), root)
  expect_identical(Sys.getenv("SIM_DATA_ROOT"), file.path(root, "data"))
})

test_that("a fixture made from a golden run passes compare_golden() with that run", {
  fixture <- temp_fixture()
  make_quietly("toy_two_arm", current = run, fixture = fixture)

  expect_no_error(compare(run, fixture))
})

test_that("timings, timestamps and paths are ignored", {
  fixture <- temp_fixture()
  make_quietly("toy_two_arm", current = run, fixture = fixture)
  later <- run
  later$rows$time_seconds <- later$rows$time_seconds + 10
  later$rows$created_at <- Sys.time()
  later$rows$unit_path <- "results/units/welch_t/abc.rds"

  expect_no_error(compare(later, fixture))
})

# A temporary change to welch_t's output: its estimates shift by 0.1.
shift_welch_t <- function(run) {
  welch <- run$rows$method == "welch_t"
  run$rows$estimate[welch] <- run$rows$estimate[welch] + 0.1
  run
}

test_that("changed rows of a method whose version did not change fail with 'bump needed'", {
  fixture <- temp_fixture()
  make_quietly("toy_two_arm", current = run, fixture = fixture)
  changed <- shift_welch_t(run)

  expect_error(compare(changed, fixture), "bump needed.*welch_t")
  expect_error(
    compare(changed, fixture, list(welch_t = "estimate")),
    "bump needed.*welch_t"
  )
})

test_that("after a bump, a difference on the allowed list passes and one outside it fails", {
  fixture <- temp_fixture()
  make_quietly("toy_two_arm", current = run, fixture = fixture)
  changed <- shift_welch_t(run)
  changed$versions$methods[["welch_t"]] <- changed$versions$methods[["welch_t"]] + 1L
  compare_changed <- function(allowed) compare(changed, fixture, allowed)

  expect_no_error(compare_changed(list(welch_t = "estimate")))
  expect_no_error(compare_changed(list(welch_t = "*")))
  expect_error(compare_changed(list()), "outside the allowed list.*welch_t: estimate")
  expect_error(compare_changed(list(welch_t = "se")), "welch_t: estimate")
  expect_error(compare_changed(list(wilcoxon = "estimate")), "welch_t: estimate")
})

test_that("a bumped shared version (generator, schemas) explains changed rows: no 'bump needed'", {
  fixture <- temp_fixture()
  make_quietly("toy_two_arm", current = run, fixture = fixture)
  changed <- shift_welch_t(run)
  changed$versions$shared[["generator"]] <- changed$versions$shared[["generator"]] + 1L

  expect_no_error(compare(changed, fixture, list(welch_t = "estimate")))
})

test_that("a method added to the experiment is a difference that only '*' allows", {
  fixture <- temp_fixture()
  make_quietly("toy_two_arm", current = run, fixture = fixture)
  added <- run
  extra <- run$rows[run$rows$method == "welch_t", ]
  extra$method <- "welch_copy"
  added$rows <- rbind(run$rows, extra)
  added$versions$methods[["welch_copy"]] <- 1L
  compare_added <- function(allowed) compare(added, fixture, allowed)

  expect_error(compare_added(list(welch_copy = "estimate")), "welch_copy: rows or columns differ")
  expect_no_error(compare_added(list(welch_copy = "*")))
})

test_that("compare_golden() without a fixture stops and points to make_golden()", {
  missing <- file.path(withr::local_tempdir(), "golden_none.rds")

  expect_error(compare(run, missing), "make_golden")
})

test_that("make_golden() refuses to regenerate over differences outside the allowed list or a missing bump", {
  fixture <- temp_fixture()
  make_quietly("toy_two_arm", current = run, fixture = fixture)
  changed <- shift_welch_t(run)

  expect_error(golden$make_golden("toy_two_arm", current = changed, fixture = fixture), "bump needed")
  changed$versions$methods[["welch_t"]] <- changed$versions$methods[["welch_t"]] + 1L
  expect_error(golden$make_golden("toy_two_arm", current = changed, fixture = fixture), "outside the allowed list")
  expect_no_error(compare(run, fixture))

  messages <- testthat::capture_messages(
    golden$make_golden("toy_two_arm", allowed = list(welch_t = "estimate"), current = changed, fixture = fixture)
  )
  expect_match(messages, "welch_t: estimate", all = FALSE)
  expect_match(messages, "version changes: welch_t 1 -> 2", all = FALSE)
  expect_no_error(compare(changed, fixture))
})

test_that("the fixture holds no timings and the versions of each method", {
  fixture <- temp_fixture()
  make_quietly("toy_two_arm", current = run, fixture = fixture)
  stored <- readRDS(fixture)

  expect_false("time_seconds" %in% names(stored$rows))
  expect_named(stored$versions$methods, c("welch_t", "wilcoxon", "iterative_fit"))
  expect_type(stored$versions$methods, "integer")
})

test_that("the golden run covers the first two scenarios with B = 2", {
  expect_identical(sort(unique(run$rows$scenario_id)), 1:2)
  expect_identical(sort(unique(run$rows$replicate)), 1:2)
  expect_identical(nrow(run$rows), 2L * 2L * 3L)
})

test_that("make_golden() does not write the committed fixture while tests run", {
  expect_error(golden$make_golden("toy_two_arm", current = run), "while tests run")
})

test_that("equal infinite values and a method missing from the versions are handled", {
  infinite <- run
  infinite$rows$df[infinite$rows$method == "welch_t"] <- Inf
  fixture <- temp_fixture()
  make_quietly("toy_two_arm", current = infinite, fixture = fixture)

  expect_no_error(compare(infinite, fixture))

  unversioned <- shift_welch_t(infinite)
  unversioned$versions$methods <- unversioned$versions$methods[c("wilcoxon", "iterative_fit")]
  expect_error(compare(unversioned, fixture), "outside the allowed list.*welch_t: estimate")
})
