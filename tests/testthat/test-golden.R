# The golden workflow (TEMPLATE_DESIGN.md Section 8): compare_golden() and make_golden(), tested
# with a golden run of the study experiment (helper-study.R) changed by hand and a temporary
# fixture.

box::use(tests/testthat/fixtures/golden, R/pipeline)

run <- golden$golden_run(study_experiment)

# The methods of the experiment, in its order; `changed_method` is the one the tests change.
experiment_methods <- local({
  env <- new.env()
  sys.source(file.path(repo_root, "experiments", paste0(study_experiment, ".R")), envir = env)
  env$settings()$methods
})
changed_method <- study_methods[[1L]]
other_method <- setdiff(experiment_methods, changed_method)[[1L]]

temp_fixture <- function(env = parent.frame()) {
  withr::local_tempfile(fileext = ".rds", .local_envir = env)
}

make_quietly <- function(...) suppressMessages(golden$make_golden(...))

compare <- function(current, fixture, allowed = list()) {
  golden$compare_golden(study_experiment, allowed = allowed, current = current, fixture = fixture)
}

# A named list: method -> columns.
allow <- function(method, columns) stats::setNames(list(columns), method)

test_that("the changed method is in the study experiment and returns estimates", {
  expect_true(changed_method %in% experiment_methods)
  expect_false(all(is.na(run$rows$estimate[run$rows$method == changed_method])))
})

test_that("a golden run uses a temporary store and leaves the current store alone", {
  root <- local_results_root()

  golden$golden_run(study_experiment)

  expect_length(list.files(root, recursive = TRUE, all.files = TRUE), 0L)
  expect_identical(Sys.getenv("SIM_RESULTS_ROOT"), root)
  expect_identical(Sys.getenv("SIM_DATA_ROOT"), file.path(root, "data"))
})

test_that("a fixture made from a golden run passes compare_golden() with that run", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)

  expect_no_error(compare(run, fixture))
})

test_that("timings, timestamps and paths are ignored", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)
  later <- run
  later$rows$time_seconds <- later$rows$time_seconds + 10
  later$rows$created_at <- Sys.time()
  later$rows$unit_path <- paste0("results/units/", changed_method, "/abc.rds")

  expect_no_error(compare(later, fixture))
})

# A temporary change to the changed method's output: its estimates shift by 0.1.
shift_estimates <- function(run) {
  changed <- run$rows$method == changed_method
  run$rows$estimate[changed] <- run$rows$estimate[changed] + 0.1
  run
}

bump <- function(run) {
  run$versions$methods[[changed_method]] <- run$versions$methods[[changed_method]] + 1L
  run
}

test_that("changed rows of a method whose version did not change fail with 'bump needed'", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)
  changed <- shift_estimates(run)

  expect_error(compare(changed, fixture), paste0("bump needed.*", changed_method))
  expect_error(
    compare(changed, fixture, allow(changed_method, "estimate")),
    paste0("bump needed.*", changed_method)
  )
})

test_that("after a bump, a difference on the allowed list passes and one outside it fails", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)
  changed <- bump(shift_estimates(run))
  compare_changed <- function(allowed) compare(changed, fixture, allowed)
  difference <- paste0(changed_method, ": estimate")

  expect_no_error(compare_changed(allow(changed_method, "estimate")))
  expect_no_error(compare_changed(allow(changed_method, "*")))
  expect_error(compare_changed(list()), paste0("outside the allowed list.*", difference))
  expect_error(compare_changed(allow(changed_method, "se")), difference)
  expect_error(compare_changed(allow(other_method, "estimate")), difference)
})

test_that("a bumped shared version (generator, schemas) explains changed rows: no 'bump needed'", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)
  changed <- shift_estimates(run)
  changed$versions$shared[["generator"]] <- changed$versions$shared[["generator"]] + 1L

  expect_no_error(compare(changed, fixture, allow(changed_method, "estimate")))
})

test_that("a bumped RNG scheme version explains changed rows: no 'bump needed'", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)
  changed <- shift_estimates(run)
  changed$versions$shared[["rng_scheme"]] <- changed$versions$shared[["rng_scheme"]] + 1L

  expect_no_error(compare(changed, fixture, allow(changed_method, "estimate")))
})

test_that("the 'bump needed' message names the RNG scheme among the shared versions", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)

  expect_error(compare(shift_estimates(run), fixture), "bump needed.*shared version.*rng_scheme")
})

test_that("the shared versions hold the RNG scheme version", {
  expect_identical(run$versions$shared[["rng_scheme"]], pipeline$rng_scheme_version)
})

test_that("a golden run is serial: it starts no cluster", {
  expect_true(length(run$messages) > 0L)
  expect_false(any(grepl("worker(s)", run$messages, fixed = TRUE)))
})

test_that("a method added to the experiment is a difference that only '*' allows", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)
  added <- run
  extra <- run$rows[run$rows$method == changed_method, ]
  extra$method <- "added_copy"
  added$rows <- rbind(run$rows, extra)
  added$versions$methods[["added_copy"]] <- 1L
  compare_added <- function(allowed) compare(added, fixture, allowed)

  expect_error(compare_added(list(added_copy = "estimate")), "added_copy: rows or columns differ")
  expect_no_error(compare_added(list(added_copy = "*")))
})

test_that("compare_golden() without a fixture stops and points to make_golden()", {
  missing <- file.path(withr::local_tempdir(), "golden_none.rds")

  expect_error(compare(run, missing), "make_golden")
})

test_that("make_golden() refuses to regenerate over differences outside the allowed list or a missing bump", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)
  changed <- shift_estimates(run)

  expect_error(golden$make_golden(study_experiment, current = changed, fixture = fixture), "bump needed")
  changed <- bump(changed)
  expect_error(golden$make_golden(study_experiment, current = changed, fixture = fixture), "outside the allowed list")
  expect_no_error(compare(run, fixture))

  messages <- testthat::capture_messages(
    golden$make_golden(
      study_experiment,
      allowed = allow(changed_method, "estimate"), current = changed, fixture = fixture
    )
  )
  old_version <- run$versions$methods[[changed_method]]
  expect_match(messages, paste0(changed_method, ": estimate"), all = FALSE)
  expect_match(
    messages,
    paste0("version changes: ", changed_method, " ", old_version, " -> ", old_version + 1L),
    all = FALSE
  )
  expect_no_error(compare(changed, fixture))
})

test_that("the fixture holds no timings and the versions of each method", {
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = run, fixture = fixture)
  stored <- readRDS(fixture)

  expect_named(stored, c("rows", "versions"))
  expect_false("time_seconds" %in% names(stored$rows))
  expect_named(stored$versions$methods, experiment_methods)
  expect_type(stored$versions$methods, "integer")
})

test_that("the golden run covers the first two scenarios with B = 2", {
  expect_identical(sort(unique(run$rows$scenario_id)), 1:2)
  expect_identical(sort(unique(run$rows$replicate)), 1:2)
  expect_identical(nrow(run$rows), 2L * 2L * length(experiment_methods))
})

test_that("make_golden() does not write the committed fixture while tests run", {
  expect_error(golden$make_golden(study_experiment, current = run), "while tests run")
})

test_that("equal infinite values and a method missing from the versions are handled", {
  infinite <- run
  infinite$rows$estimate[infinite$rows$method == other_method] <- Inf
  fixture <- temp_fixture()
  make_quietly(study_experiment, current = infinite, fixture = fixture)

  expect_no_error(compare(infinite, fixture))

  unversioned <- shift_estimates(infinite)
  unversioned$versions$methods <- unversioned$versions$methods[setdiff(experiment_methods, changed_method)]
  expect_error(compare(unversioned, fixture), paste0("outside the allowed list.*", changed_method, ": estimate"))
})
