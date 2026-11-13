# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: golden (test fixture) ---------------------------------------------------------------
# Purpose: the golden workflow. Guards the result rows of an experiment against unintended
#   changes and catches missing method version bumps (TEMPLATE_DESIGN.md Sections 5 and 8).
#
# Exports:
#   golden_run(experiment) -> list(rows, versions)
#     Runs experiments/<experiment>.R with its full settings() cut to the first two scenarios
#     and B = 2. rows: the result rows. versions: methods (each method's version) and shared
#     (generate$version, generate$data_schema_version, methods$results_schema_version,
#     methods$convergence_status_version).
#   compare_golden(experiment, allowed = list(), current = golden_run(experiment),
#                  fixture = fixture_path(experiment)) -> the differences, invisibly
#     Compares current with the fixture. allowed: named list, method -> result columns that may
#     differ, or "*" for any difference of that method (added, removed, other rows or columns).
#   make_golden(experiment, allowed = list(), current = golden_run(experiment),
#               fixture = fixture_path(experiment)) -> the fixture path, invisibly
#     The only way to create or regenerate a fixture. With an existing fixture it first runs the
#     check of compare_golden() with the same allowed list and stops if that fails. Reports the
#     accepted differences (list them in the commit message).
#   fixture_path(experiment) -> tests/testthat/fixtures/golden_<experiment>.rds
#
# Workflow:
#   1. A golden test fails after a change that should not affect results: fix the code.
#   2. After an intended change: bump the changed method's version, then run
#      compare_golden(experiment, allowed = list(...)) with the differences you expect.
#   3. Only then make_golden(experiment, allowed = list(...)), and list the differences and the
#      reason in the commit message. Never regenerate "to be safe" or to make a test pass.
#
# Invariants:
#   - Ignored: timings (time_seconds, *_seconds), timestamps (*_at, POSIXt and Date columns) and
#     paths (path, *_path). The fixture does not store them.
#   - Rows are compared per method, keyed by scenario_id and replicate; doubles agree within a
#     relative tolerance of 1e-8, NA must match NA.
#   - A change of versions alone is not a difference.
# Errors:
#   - "bump needed": a method's rows changed while its version and every shared version stayed
#     the same. This fails even when the difference is allowed.
#   - A difference outside allowed, listing each method and its columns.
#   - compare_golden() without a fixture; make_golden() on the committed fixture while tests run.
# Tests: tests/testthat/test-golden.R, tests/testthat/test-golden-<experiment>.R
# ---------------------------------------------------------------------------------------------
# nolint end

box::use(R/pipeline, R/methods, R/generate)

fixtures_dir <- box::file()
repo_root <- box::file("..", "..", "..")

#' @export
fixture_path <- function(experiment) {
  file.path(fixtures_dir, paste0("golden_", experiment, ".rds"))
}

#' @export
golden_run <- function(experiment) {
  env <- new.env()
  sys.source(file.path(repo_root, "experiments", paste0(experiment, ".R")), envir = env)
  settings <- env$settings()
  settings$grid <- settings$grid[seq_len(2L), ]
  settings$B <- 2L
  run <- suppressMessages(pipeline$run_experiment(settings))
  specs <- methods$registry()[settings$methods]
  list(
    rows = run$results,
    versions = list(
      methods = vapply(specs, function(spec) spec$version, integer(1L)),
      shared = c(
        generator = generate$version,
        data_schema = generate$data_schema_version,
        results_schema = methods$results_schema_version,
        convergence_status = methods$convergence_status_version
      )
    )
  )
}

# Timings, timestamps and paths change from run to run and machine to machine.
ignored_pattern <- "(^|_)(seconds|at|path)$"

drop_ignored <- function(rows) {
  ignored <- grepl(ignored_pattern, names(rows)) |
    vapply(rows, function(column) inherits(column, c("POSIXt", "Date")), logical(1L))
  rows[!ignored]
}

tolerance <- 1e-8

same_values <- function(a, b) {
  if (!identical(typeof(a), typeof(b)) || !identical(is.na(a), is.na(b))) {
    return(FALSE)
  }
  known <- !is.na(a)
  if (is.double(a)) {
    all(abs(a[known] - b[known]) <= tolerance * pmax(1, abs(b[known])))
  } else {
    identical(a[known], b[known])
  }
}

# The rows of one method, ordered by scenario_id and replicate.
method_rows <- function(rows, method) {
  rows <- rows[rows$method == method, , drop = FALSE]
  rows[order(rows$scenario_id, rows$replicate), , drop = FALSE]
}

# The differences of one method: the result columns whose values differ, or "*" when the method
# is missing on one side or its row keys or columns differ.
method_difference <- function(stored, current, method) {
  stored <- method_rows(stored, method)
  current <- method_rows(current, method)
  same_shape <- nrow(stored) > 0L && nrow(current) > 0L && identical(names(stored), names(current)) &&
    identical(stored$scenario_id, current$scenario_id) && identical(stored$replicate, current$replicate)
  if (!same_shape) {
    return("*")
  }
  differs <- !vapply(names(stored), function(column) same_values(stored[[column]], current[[column]]), logical(1L))
  names(stored)[differs]
}

# Named list: method -> its differences, for every method with one.
differences <- function(stored, current) {
  stored <- drop_ignored(stored)
  current <- drop_ignored(current)
  all_methods <- union(unique(stored$method), unique(current$method))
  found <- lapply(stats::setNames(all_methods, all_methods), function(method) {
    method_difference(stored, current, method)
  })
  found[lengths(found) > 0L]
}

# Methods whose rows changed while their version and every shared version stayed the same.
bump_needed <- function(found, stored_versions, current_versions) {
  if (!identical(stored_versions$shared, current_versions$shared)) {
    return(character())
  }
  Filter(function(method) {
    identical(stored_versions$methods[method], current_versions$methods[method])
  }, names(found))
}

describe <- function(found) {
  vapply(names(found), function(method) {
    columns <- found[[method]]
    what <- if (identical(columns, "*")) "rows or columns differ" else paste(columns, collapse = ", ")
    paste0("  ", method, ": ", what)
  }, character(1L))
}

# Stops on a missing bump, then on differences outside `allowed`; returns the differences.
check <- function(stored, current, allowed) {
  found <- differences(stored$rows, current$rows)
  missing_bump <- bump_needed(found, stored$versions, current$versions)
  if (length(missing_bump) > 0L) {
    stop(
      "Golden rows changed, bump needed: ", paste(missing_bump, collapse = ", "),
      ". Raise the method's spec$version (R/methods/<name>/__init__.R); never regenerate the ",
      "fixture to make the test pass.\n", paste(describe(found[missing_bump]), collapse = "\n"),
      call. = FALSE
    )
  }
  unexpected <- not_allowed(found, allowed)
  if (length(unexpected) > 0L) {
    stop(
      "Golden rows differ outside the allowed list:\n", paste(describe(unexpected), collapse = "\n"),
      "\nIf the change is intended, list it in `allowed` (method = columns, or \"*\").",
      call. = FALSE
    )
  }
  invisible(found)
}

# The part of each difference that `allowed` does not cover.
not_allowed <- function(found, allowed) {
  left <- lapply(stats::setNames(names(found), names(found)), function(method) {
    ok <- allowed[[method]]
    if ("*" %in% ok) character() else setdiff(found[[method]], ok)
  })
  left[lengths(left) > 0L]
}

read_fixture <- function(experiment, fixture) {
  if (!file.exists(fixture)) {
    stop(
      "No golden fixture for '", experiment, "' at ", fixture, ". Create it with make_golden('", experiment, "').",
      call. = FALSE
    )
  }
  readRDS(fixture)
}

#' @export
compare_golden <- function(experiment, allowed = list(), current = golden_run(experiment),
                           fixture = fixture_path(experiment)) {
  check(read_fixture(experiment, fixture), current, allowed)
}

#' @export
make_golden <- function(experiment, allowed = list(), current = golden_run(experiment),
                        fixture = fixture_path(experiment)) {
  committed <- normalizePath(fixture_path(experiment), mustWork = FALSE)
  if (testthat::is_testing() && identical(normalizePath(fixture, mustWork = FALSE), committed)) {
    stop("make_golden() does not write the committed fixture while tests run.", call. = FALSE)
  }
  if (file.exists(fixture)) {
    found <- check(readRDS(fixture), current, allowed)
    if (length(found) > 0L) {
      message("make_golden('", experiment, "'): accepted differences:\n", paste(describe(found), collapse = "\n"))
    }
  }
  current$rows <- drop_ignored(current$rows)
  saveRDS(current, fixture)
  message("make_golden('", experiment, "'): wrote ", fixture)
  invisible(fixture)
}
