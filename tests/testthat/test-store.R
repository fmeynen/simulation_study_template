# Method and experiment names in this file are labels only: the store never runs a method, so
# they need not be registered. The pinned run key below depends on the names in key_settings().
box::use(R/store)

key_settings <- function() {
  list(
    name = "toy_two_arm",
    grid = data.frame(scenario_id = 1:4, n = c(5L, 8L, 5L, 8L), effect = c(0, 0, 0.5, 0.5), distribution = "normal"),
    B = 3L,
    seed_base = 1L,
    methods = c("welch_t", "wilcoxon"),
    method_settings = list(),
    alpha = 0.05
  )
}

key_versions <- function() {
  list(welch_t = 1L, wilcoxon = 1L, generator = 1L, data_schema_version = 1L)
}

# A tiny run record, built by hand (no pipeline run).
run_inputs <- function(name = "store_test", smoke = NULL) {
  settings <- list(
    name = name,
    grid = data.frame(scenario_id = 1:2, n = 5L, effect = c(0, 1), distribution = "normal"),
    B = 2L,
    seed_base = 7L,
    methods = "method_a",
    method_settings = list(method_a = list()),
    alpha = 0.05,
    smoke = smoke
  )
  settings <- settings[!vapply(settings, is.null, logical(1L))]
  list(
    settings = settings,
    versions = list(method_a = 1L, generator = 1L),
    units = data.frame(
      scenario_id = 1:2, method = "method_a", method_version = 1L, status = "success",
      n_replicates = 2L, n_failures = 0L, time_seconds = c(0.01, 0.02)
    ),
    results = data.frame(
      scenario_id = c(1L, 1L, 2L, 2L), replicate = c(1L, 2L, 1L, 2L), estimate = c(0.1, -0.2, 1.1, 0.9)
    ),
    aggregation = data.frame(scenario_id = 1:2, method = "method_a", n_replicates = 2L, bias = c(-0.05, 0))
  )
}

save_inputs <- function(inputs) {
  store$save_run(inputs$settings, inputs$versions, inputs$units, inputs$results, inputs$aggregation)
}

# Run key ------------------------------------------------------------------------------------

test_that("the run key is pinned for a fixed input", {
  # This literal guards key stability across R and package versions (digest, serialisation).
  # Never regenerate it to make this test pass: a changed key orphans every stored run.
  expect_identical(store$run_key(key_settings(), key_versions()), "af8decbf0d949513")
})

test_that("the run key does not depend on the order of settings, top level or nested", {
  settings <- key_settings()
  settings$method_settings <- list(method_a = list(a = 1, b = "x"), method_b = list(exact = TRUE))
  reordered <- rev(settings)
  reordered$method_settings <- list(method_b = list(exact = TRUE), method_a = list(b = "x", a = 1))

  expect_identical(store$run_key(reordered, rev(key_versions())), store$run_key(settings, key_versions()))
})

test_that("the run key ignores parallel and n_cores", {
  key <- store$run_key(key_settings(), key_versions())

  expect_identical(store$run_key(c(key_settings(), list(parallel = TRUE, n_cores = 4L)), key_versions()), key)
  expect_identical(store$run_key(c(key_settings(), list(parallel = FALSE, n_cores = 1L)), key_versions()), key)
})

test_that("the run key is the same for B = 3L and B = 3, and for other grid row names", {
  key <- store$run_key(key_settings(), key_versions())
  settings <- key_settings()
  settings$B <- 3
  expect_identical(store$run_key(settings, key_versions()), key)

  settings <- key_settings()
  rownames(settings$grid) <- c("11", "12", "13", "14")
  expect_identical(store$run_key(settings, key_versions()), key)
})

test_that("the run key changes with B, the grid, a method version and a schema version", {
  key <- store$run_key(key_settings(), key_versions())

  settings <- key_settings()
  settings$B <- 4L
  expect_false(store$run_key(settings, key_versions()) == key)

  settings <- key_settings()
  settings$grid$effect[2L] <- 0.25
  expect_false(store$run_key(settings, key_versions()) == key)

  versions <- key_versions()
  versions$method_a <- 2L
  expect_false(store$run_key(key_settings(), versions) == key)

  versions <- key_versions()
  versions$data_schema_version <- 2L
  expect_false(store$run_key(key_settings(), versions) == key)
})

# Results root -------------------------------------------------------------------------------

test_that("results_root() is SIM_RESULTS_ROOT when set, otherwise results/ in the repo root", {
  withr::local_envvar(SIM_RESULTS_ROOT = "")
  expect_identical(store$results_root(), file.path(repo_root, "results"))

  withr::local_envvar(SIM_RESULTS_ROOT = "some/where")
  expect_identical(store$results_root(), "some/where")
})

# save_run() and load_run() ------------------------------------------------------------------

test_that("save_run() writes the run folder and summary and load_run() reads them back", {
  root <- local_results_root()
  inputs <- run_inputs()
  run <- save_inputs(inputs)
  key <- store$run_key(inputs$settings, inputs$versions)

  expect_identical(run$experiment, "store_test")
  expect_identical(run$run_key, key)
  expect_identical(run$run_dir, file.path(root, "runs", "store_test", key))
  expect_setequal(list.files(run$run_dir), c("manifest.rds", "combined.rds", "aggregation.rds"))
  expect_identical(run$summary_csv, file.path(root, "summaries", "store_test", paste0(key, ".csv")))
  expect_identical(run$summary_json, file.path(root, "summaries", "store_test", paste0(key, ".json")))
  expect_true(all(file.exists(c(run$summary_csv, run$summary_json))))

  loaded <- store$load_run("store_test", key)
  manifest <- loaded$manifest
  expect_named(
    manifest,
    c("run_key", "experiment", "smoke", "settings", "versions", "units", "created_at", "git_commit")
  )
  expect_identical(manifest$run_key, key)
  expect_identical(manifest$experiment, "store_test")
  expect_false(manifest$smoke)
  expect_identical(manifest$settings, inputs$settings)
  expect_identical(manifest$versions, inputs$versions)
  expect_identical(manifest$units, inputs$units)
  expect_match(manifest$created_at, "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}[+-]\\d{2}:\\d{2}$")
  expect_type(manifest$git_commit, "character")
  expect_identical(loaded$combined, list(results = inputs$results, grid = inputs$settings$grid))
  expect_identical(loaded$aggregation, inputs$aggregation)
})

test_that("the summary CSV holds the aggregation rows and the JSON the run key", {
  local_results_root()
  inputs <- run_inputs()
  run <- save_inputs(inputs)

  csv <- utils::read.csv(run$summary_csv)
  expect_identical(nrow(csv), nrow(inputs$aggregation))
  expect_identical(names(csv), names(inputs$aggregation))
  expect_identical(csv$scenario_id, inputs$aggregation$scenario_id)
  expect_identical(csv$bias, inputs$aggregation$bias)

  json <- jsonlite::fromJSON(run$summary_json)
  expect_identical(json$run_key, run$run_key)
  expect_identical(json$experiment, "store_test")
  expect_false(json$smoke)
  expect_identical(nrow(json$settings$grid), nrow(inputs$settings$grid))
  expect_identical(json$versions$method_a, 1L)
  expect_true(all(c("created_at", "git_commit") %in% names(json)))
})

test_that("smoke runs get the _smoke suffix; smoke, full and other experiments never share a place", {
  local_results_root()
  full <- save_inputs(run_inputs())
  smoke <- save_inputs(run_inputs(smoke = TRUE))
  other <- save_inputs(run_inputs(name = "other-test"))

  expect_true(store$load_run("store_test", smoke$run_key)$manifest$smoke)
  expect_match(basename(smoke$summary_csv), "^[0-9a-f]{16}_smoke\\.csv$")
  expect_match(basename(smoke$summary_json), "^[0-9a-f]{16}_smoke\\.json$")
  expect_match(basename(full$summary_csv), "^[0-9a-f]{16}\\.csv$")

  places <- unlist(lapply(list(full, smoke, other), `[`, c("run_dir", "summary_csv", "summary_json")))
  expect_identical(anyDuplicated(places), 0L)
})

test_that("saving the same run twice overwrites its files and leaves no temporary files", {
  local_results_root()
  inputs <- run_inputs()
  first <- save_inputs(inputs)
  inputs$aggregation$bias <- c(1, 2)
  second <- save_inputs(inputs)

  expect_identical(second$run_key, first$run_key)
  expect_identical(store$load_run("store_test", first$run_key)$aggregation$bias, c(1, 2))
  expect_equal(utils::read.csv(second$summary_csv)$bias, c(1, 2))
  expect_setequal(list.files(second$run_dir), c("manifest.rds", "combined.rds", "aggregation.rds"))
  expect_setequal(list.files(dirname(second$summary_csv)), basename(c(second$summary_csv, second$summary_json)))
})

test_that("load_run() stops for an unknown run, naming it, the folder and how to make it", {
  root <- local_results_root()
  folder <- file.path(root, "runs", "store_test", "0123456789abcdef")

  expect_error(
    store$load_run("store_test", "0123456789abcdef"),
    "'0123456789abcdef'.*'store_test'.*experiments/store_test\\.R first"
  )
  expect_error(store$load_run("store_test", "0123456789abcdef"), folder, fixed = TRUE)
})

test_that("load_summary() reads the summary of a full or a smoke run back as the aggregation table", {
  local_results_root()
  full <- run_inputs()
  smoke <- run_inputs(smoke = TRUE)
  smoke$aggregation$bias <- c(1, 2)
  full_run <- save_inputs(full)
  smoke_run <- save_inputs(smoke)

  expect_equal(store$load_summary("store_test", full_run$run_key, smoke = FALSE), full$aggregation)
  expect_equal(store$load_summary("store_test", smoke_run$run_key, smoke = TRUE), smoke$aggregation)
})

test_that("load_summary() keeps string columns as strings and reads NA back as NA", {
  local_results_root()
  inputs <- run_inputs()
  inputs$aggregation$distribution <- c("normal", "lognormal")
  inputs$aggregation$power <- c(NA, 0.5)
  run <- save_inputs(inputs)

  summary <- store$load_summary("store_test", run$run_key, smoke = FALSE)
  expect_type(summary$method, "character")
  expect_identical(summary$distribution, c("normal", "lognormal"))
  expect_identical(summary$power, c(NA, 0.5))
})

test_that("load_summary() reads a column that is NA throughout back as double, not logical", {
  local_results_root()
  inputs <- run_inputs()
  inputs$aggregation$power <- NA_real_
  run <- save_inputs(inputs)

  expect_identical(store$load_summary("store_test", run$run_key, smoke = FALSE)$power, c(NA_real_, NA_real_))
})

test_that("load_summary() stops for a missing summary, naming it, the file and how to make it", {
  root <- local_results_root()
  run <- save_inputs(run_inputs())
  file <- file.path(root, "summaries", "store_test", paste0(run$run_key, "_smoke.csv"))

  expect_error(
    store$load_summary("store_test", run$run_key, smoke = TRUE),
    paste0("'", run$run_key, "'.*'store_test'.*experiments/store_test\\.R first")
  )
  expect_error(store$load_summary("store_test", run$run_key, smoke = TRUE), file, fixed = TRUE)
  expect_error(store$load_summary("store_test", "0123456789abcdef", smoke = FALSE), "first")
})

test_that("an unsafe experiment name or run key stops", {
  local_results_root()

  expect_error(save_inputs(run_inputs(name = "../escape")), "experiment name")
  expect_error(store$load_run("a b", "0123456789abcdef"), "experiment name")
  expect_error(store$load_summary("a b", "0123456789abcdef", smoke = FALSE), "experiment name")
  expect_error(store$load_summary("store_test", "../x", smoke = FALSE), "run key")
  expect_error(store$load_summary("store_test", "0123456789abcdef", smoke = NA), "smoke")
})

# Git ignores --------------------------------------------------------------------------------

test_that("run folders and smoke summaries are git-ignored, full summaries are not", {
  git <- Sys.which("git")
  skip_if(!nzchar(git), "git is not available")
  ignored <- function(path) {
    suppressWarnings(system2(git, c("-C", shQuote(repo_root), "check-ignore", "-q", path))) == 0L
  }
  key <- "0123456789abcdef"

  expect_true(ignored(paste0("results/runs/store_test/", key, "/manifest.rds")))
  expect_true(ignored(paste0("results/summaries/store_test/", key, "_smoke.csv")))
  expect_false(ignored(paste0("results/summaries/store_test/", key, ".csv")))
  expect_true(ignored(paste0("results/units/method_a/", key, ".rds")))
  expect_true(ignored(paste0("data/generated/generator_a/", key, ".rds")))
  expect_true(ignored("results/index.sqlite"))
})

# Stored files: cached() and the index -------------------------------------------------------

# A compute function that counts its calls.
counting <- function(value) {
  calls <- 0L
  list(
    compute = function() {
      calls <<- calls + 1L
      value
    },
    calls = function() calls
  )
}

cache_unit <- function(compute, key = list(scenario_key = "abc", method = "method_a", method_version = 1L)) {
  store$cached("unit", key, compute,
    source = "method_a", source_version = 1L,
    schema_versions = list(results_schema = 1L)
  )
}

index_rows <- function(root) {
  con <- DBI::dbConnect(RSQLite::SQLite(), file.path(root, "index.sqlite"))
  on.exit(DBI::dbDisconnect(con))
  DBI::dbReadTable(con, "files")
}

test_that("hash_key() gives 16 hex characters and run_key() is the hash of settings and versions", {
  key <- store$hash_key(list(a = 1, b = "x"))
  settings <- key_settings()
  settings <- settings[setdiff(names(settings), c("parallel", "n_cores", "method_settings"))]

  expect_match(key, "^[0-9a-f]{16}$")
  expect_identical(store$hash_key(list(b = "x", a = 1L)), key)
  expect_identical(
    store$run_key(key_settings(), key_versions()),
    store$hash_key(list(settings = settings, versions = key_versions()))
  )
})

test_that("data_root() is SIM_DATA_ROOT when set, otherwise data/ in the repo root", {
  withr::local_envvar(SIM_DATA_ROOT = "")
  expect_identical(store$data_root(), file.path(repo_root, "data"))

  withr::local_envvar(SIM_DATA_ROOT = "else/where")
  expect_identical(store$data_root(), "else/where")
})

test_that("local_results_root() points the data root into the temporary root too", {
  root <- local_results_root()

  expect_identical(store$data_root(), file.path(root, "data"))
})

test_that("cached() computes and stores a unit once, then reuses it", {
  root <- local_results_root()
  counter <- counting(data.frame(x = 1:3))

  expect_message(first <- cache_unit(counter$compute), "computing unit .*no index entry")
  expect_silent(second <- cache_unit(counter$compute))

  expect_identical(counter$calls(), 1L)
  expect_identical(first$status, "computed")
  expect_identical(second$status, "skipped_existing")
  expect_identical(first$reason, "no index entry")
  expect_identical(second$reason, NA_character_)
  expect_identical(second$value, data.frame(x = 1:3))
  expect_identical(first$key, second$key)
  expect_match(first$key, "^[0-9a-f]{16}$")
  expect_identical(first$path, file.path(root, "units", "method_a", paste0(first$key, ".rds")))
  expect_identical(first$relative_path, paste0("units/method_a/", first$key, ".rds"))
  expect_identical(second$relative_path, first$relative_path)
  expect_identical(readRDS(first$path), data.frame(x = 1:3))
})

test_that("the key of cached() is hashed like hash_key(): order and integer type do not matter", {
  local_results_root()
  counter <- counting(1)

  first <- suppressMessages(cache_unit(counter$compute, key = list(a = 1L, b = list(c = "x", d = 2))))
  second <- cache_unit(counter$compute, key = list(b = list(d = 2L, c = "x"), a = 1))

  expect_identical(second$status, "skipped_existing")
  expect_identical(first$key, store$hash_key(list(a = 1, b = list(c = "x", d = 2))))
})

test_that("generated data goes under the data root, keyed separately from units", {
  root <- local_results_root()
  key <- list(scenario = list(n = 5), seed_base = 1)

  generated <- suppressMessages(
    store$cached("generated", key, function() "data", source = "generator_a", source_version = 1L)
  )
  unit <- suppressMessages(store$cached("unit", key, function() "rows", source = "method_a", source_version = 1L))

  expect_identical(generated$path, file.path(root, "data", "generated", "generator_a", paste0(generated$key, ".rds")))
  expect_identical(unit$status, "computed")
  expect_identical(unit$value, "rows")
  expect_identical(readRDS(generated$path), "data")
})

test_that("a different key computes a new file", {
  local_results_root()
  counter <- counting(1)

  first <- suppressMessages(cache_unit(counter$compute, key = list(a = 1)))
  second <- suppressMessages(cache_unit(counter$compute, key = list(a = 2)))

  expect_identical(counter$calls(), 2L)
  expect_false(first$key == second$key)
})

test_that("the index has one row per stored file with its metadata", {
  root <- local_results_root()
  run <- suppressMessages(cache_unit(function() 42))
  suppressMessages(store$cached("generated", list(g = 1), function() 1, source = "generator_a", source_version = 3L))

  rows <- index_rows(root)
  expect_setequal(
    names(rows),
    c(
      "kind", "key", "path", "md5", "source", "source_version", "schema_versions", "created_at",
      "git_commit", "time_seconds"
    )
  )
  expect_identical(nrow(rows), 2L)
  unit <- rows[rows$kind == "unit", ]
  expect_identical(unit$key, run$key)
  expect_identical(unit$path, paste0("units/method_a/", run$key, ".rds"))
  expect_identical(unit$md5, unname(tools::md5sum(run$path)))
  expect_identical(unit$source, "method_a")
  expect_identical(unit$source_version, 1L)
  expect_identical(jsonlite::fromJSON(unit$schema_versions), list(results_schema = 1L))
  expect_match(unit$created_at, "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}[+-]\\d{2}:\\d{2}$")
  expect_gte(unit$time_seconds, 0)
  generated <- rows[rows$kind == "generated", ]
  expect_identical(generated$path, paste0("generated/generator_a/", generated$key, ".rds"))
  expect_identical(generated$source_version, 3L)
})

test_that("a deleted file is recomputed with the reason 'file missing'", {
  root <- local_results_root()
  counter <- counting("v")
  run <- suppressMessages(cache_unit(counter$compute))
  unlink(run$path)

  expect_message(again <- cache_unit(counter$compute), "computing unit .*file missing")

  expect_identical(counter$calls(), 2L)
  expect_identical(again$status, "computed")
  expect_identical(again$reason, "file missing")
  expect_true(file.exists(run$path))
  expect_identical(nrow(index_rows(root)), 1L)
})

test_that("a file whose bytes changed is recomputed with the reason 'md5 mismatch' and overwritten", {
  root <- local_results_root()
  counter <- counting("v")
  run <- suppressMessages(cache_unit(counter$compute))
  saveRDS("tampered", run$path)

  expect_message(again <- cache_unit(counter$compute), "computing unit .*md5 mismatch")

  expect_identical(again$reason, "md5 mismatch")
  expect_identical(readRDS(run$path), "v")
  expect_identical(index_rows(root)$md5, unname(tools::md5sum(run$path)))
  expect_identical(cache_unit(counter$compute)$status, "skipped_existing")
  expect_setequal(list.files(dirname(run$path)), basename(run$path))
})

test_that("a file without an index entry is not trusted", {
  root <- local_results_root()
  suppressMessages(cache_unit(function() "v"))
  file.remove(file.path(root, "index.sqlite"))

  expect_message(again <- cache_unit(function() "w"), "no index entry")
  expect_identical(again$value, "w")
})

test_that("an error in compute() writes no file and no index row", {
  root <- local_results_root()

  expect_error(suppressMessages(cache_unit(function() stop("boom"))), "boom")

  expect_length(list.files(file.path(root, "units"), recursive = TRUE), 0L)
  expect_false(file.exists(file.path(root, "index.sqlite")) && nrow(index_rows(root)) > 0L)
})

test_that("cached() stops on an unknown kind and an unsafe source name", {
  local_results_root()

  expect_error(store$cached("cache", list(a = 1), function() 1, "method_a", 1L), "kind")
  expect_error(store$cached("unit", list(a = 1), function() 1, "../x", 1L), "source")
})

test_that("lookup() gives the reuse check of cached() without computing or reading", {
  root <- local_results_root()
  key <- list(scenario_key = "abc", method = "method_a", method_version = 1L)

  before <- store$lookup("unit", key, "method_a")
  stored <- suppressMessages(cache_unit(function() "v", key))
  after <- store$lookup("unit", key, "method_a")
  file.remove(stored$path)
  removed <- store$lookup("unit", key, "method_a")

  expect_identical(before$reason, "no index entry")
  expect_identical(after$reason, NA_character_)
  expect_identical(removed$reason, "file missing")
  expect_identical(after$key, stored$key)
  expect_identical(after$path, stored$path)
  expect_identical(after$relative_path, stored$relative_path)
  expect_named(after, c("key", "path", "relative_path", "reason"))
})

test_that("cached() records time_seconds when given, instead of the time compute() took", {
  root <- local_results_root()
  suppressMessages(store$cached("unit", list(a = 1), function() "v", "method_a", 1L, time_seconds = 12.5))

  expect_identical(index_rows(root)$time_seconds, 12.5)
})

test_that("with SIM_STORE_READ_ONLY=true every write stops and nothing is written", {
  root <- local_results_root()
  withr::local_envvar(SIM_STORE_READ_ONLY = "true")
  counter <- counting("v")

  expect_error(cache_unit(counter$compute), "SIM_STORE_READ_ONLY")
  expect_error(
    store$save_run(key_settings(), key_versions(), data.frame(), data.frame(), data.frame()),
    "SIM_STORE_READ_ONLY"
  )
  expect_identical(counter$calls(), 0L)
  expect_length(list.files(root, recursive = TRUE), 0L)
})
