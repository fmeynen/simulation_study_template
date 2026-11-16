box::use(R/pipeline, R/scenarios, R/store)

prune_settings <- function(name = "prune_test", seed_base = 1L, smoke = NULL) {
  settings <- list(
    name = name,
    grid = scenarios$build_grid(n = 5, effect = c(0, 1), distribution = "normal"),
    B = 2L,
    seed_base = seed_base,
    methods = "welch_t",
    method_settings = list(),
    alpha = 0.05,
    smoke = smoke
  )
  settings[!vapply(settings, is.null, logical(1L))]
}

run_quietly <- function(settings) {
  suppressMessages(pipeline$run_experiment(settings))
}

# Sets the creation time in a run's manifest, so tests can order runs made in the same second.
set_created_at <- function(run, created_at) {
  path <- file.path(run$run_dir, "manifest.rds")
  manifest <- readRDS(path)
  manifest$created_at <- created_at
  saveRDS(manifest, path)
}

# The stored files a run refers to: its unit paths and generated files with its scenario keys.
files_of <- function(run) {
  units <- store$load_run(run$experiment, run$run_key)$manifest$units
  files <- store$list_files()
  sort(files$path[files$path %in% units$unit_path | grepl(paste(units$scenario_key, collapse = "|"), files$path)])
}

# list_files() -------------------------------------------------------------------------------

test_that("list_files() reports every stored file, its size and the runs that use it", {
  local_results_root()
  first <- run_quietly(prune_settings(seed_base = 1L))
  second <- run_quietly(prune_settings(name = "prune_other", seed_base = 1L))
  third <- run_quietly(prune_settings(seed_base = 2L))

  files <- store$list_files()

  expect_named(
    files,
    c("path", "kind", "source", "source_version", "size_bytes", "created_at", "n_runs", "runs")
  )
  # 2 scenarios x (generated data + one welch_t unit) per seed; the two names share seed 1.
  expect_identical(nrow(files), 8L)
  expect_identical(sort(unique(files$kind)), c("generated", "unit"))
  expect_true(all(files$size_bytes > 0))
  expect_identical(files$path, sort(files$path))

  shared <- files[grepl("^units/", files$path) & files$n_runs == 2L, ]
  expect_identical(nrow(shared), 2L)
  expect_identical(
    unique(shared$runs),
    paste(sort(c(paste0("prune_other/", second$run_key), paste0("prune_test/", first$run_key))), collapse = ", ")
  )
  own <- files[files$runs == paste0("prune_test/", third$run_key), ]
  expect_identical(nrow(own), 4L)
})

test_that("list_files() lists a file no run uses with n_runs 0 and an empty runs", {
  local_results_root()
  run <- run_quietly(prune_settings())
  unlink(run$run_dir, recursive = TRUE)

  files <- store$list_files()

  expect_identical(nrow(files), 4L)
  expect_identical(files$n_runs, rep(0L, 4L))
  expect_identical(files$runs, rep("", 4L))
})

test_that("list_files() gives an empty table when nothing is stored", {
  local_results_root()

  files <- store$list_files()

  expect_identical(nrow(files), 0L)
  expect_named(
    files,
    c("path", "kind", "source", "source_version", "size_bytes", "created_at", "n_runs", "runs")
  )
})

# default_keep() -----------------------------------------------------------------------------

test_that("default_keep() keeps the latest run per experiment and every run with a full summary", {
  local_results_root()
  full <- run_quietly(prune_settings(seed_base = 1L))
  smoke_earlier <- run_quietly(prune_settings(seed_base = 2L, smoke = TRUE))
  smoke_later <- run_quietly(prune_settings(seed_base = 3L, smoke = TRUE))
  other <- run_quietly(prune_settings(name = "prune_other", seed_base = 4L, smoke = TRUE))
  set_created_at(full, "2026-01-01T12:00:00+01:00")
  # Compared as times, not as strings: 23:00 UTC is later than 00:30+02:00 (22:30 UTC).
  set_created_at(smoke_later, "2026-01-02T23:00:00+00:00")
  set_created_at(smoke_earlier, "2026-01-03T00:30:00+02:00")

  expect_identical(store$default_keep(), sort(c(full$run_key, smoke_later$run_key, other$run_key)))
})

test_that("default_keep() is empty when there are no runs", {
  local_results_root()

  expect_identical(store$default_keep(), character())
})

# prune() ------------------------------------------------------------------------------------

# The absolute path of a stored file under a test root (generated data lives under <root>/data).
disk_path <- function(root, path) {
  ifelse(grepl("^generated/", path), file.path(root, "data", path), file.path(root, path))
}

test_that("prune() in dry-run mode deletes nothing and lists exactly the unreferenced files", {
  root <- local_results_root()
  first <- run_quietly(prune_settings(seed_base = 1L))
  shared <- run_quietly(prune_settings(name = "prune_other", seed_base = 1L))
  dropped <- run_quietly(prune_settings(seed_base = 2L))
  before <- store$list_files()

  pruned <- suppressMessages(store$prune(keep = shared$run_key))

  dropped_paths <- files_of(dropped)
  expect_length(dropped_paths, 4L)
  expect_identical(pruned$files$path, dropped_paths)
  expect_identical(pruned$total_bytes, sum(file.size(disk_path(root, dropped_paths))))
  expect_true(pruned$dry_run)
  expect_identical(store$list_files(), before)
  expect_true(all(file.exists(disk_path(root, before$path))))
})

test_that("prune() says how many files it would delete and their size", {
  local_results_root()
  run_quietly(prune_settings(seed_base = 1L))
  kept <- run_quietly(prune_settings(seed_base = 2L))

  expect_message(store$prune(keep = kept$run_key), "would delete 4 stored file")
})

test_that("prune(dry_run = FALSE) deletes the files and their index rows; kept runs load and recompute nothing", {
  root <- local_results_root()
  first <- run_quietly(prune_settings(seed_base = 1L))
  shared <- run_quietly(prune_settings(name = "prune_other", seed_base = 1L))
  dropped <- run_quietly(prune_settings(seed_base = 2L))
  dropped_paths <- files_of(dropped)
  kept_paths <- files_of(first)

  pruned <- suppressMessages(store$prune(keep = c(first$run_key, shared$run_key), dry_run = FALSE))

  expect_false(pruned$dry_run)
  expect_identical(pruned$files$path, dropped_paths)
  expect_false(any(file.exists(disk_path(root, dropped_paths))))
  expect_identical(store$list_files()$path, kept_paths)

  for (run in list(first, shared)) {
    expect_identical(store$load_run(run$experiment, run$run_key)$aggregation, run$aggregation)
  }
  rerun <- run_quietly(prune_settings(seed_base = 1L))
  units <- store$load_run(rerun$experiment, rerun$run_key)$manifest$units
  expect_identical(unique(units$status), "skipped_existing")
  expect_identical(store$list_files()$path, kept_paths)
})

test_that("a pruned run still loads; rerunning it recomputes its units", {
  local_results_root()
  dropped <- run_quietly(prune_settings(seed_base = 2L))
  kept <- run_quietly(prune_settings(seed_base = 3L))
  suppressMessages(store$prune(keep = kept$run_key, dry_run = FALSE))

  expect_identical(store$load_run(dropped$experiment, dropped$run_key)$aggregation, dropped$aggregation)
  rerun <- run_quietly(prune_settings(seed_base = 2L))
  expect_identical(unique(store$load_run(rerun$experiment, rerun$run_key)$manifest$units$status), "success")
})

test_that("prune() without keep uses default_keep()", {
  local_results_root()
  full <- run_quietly(prune_settings(seed_base = 1L))
  smoke_earlier <- run_quietly(prune_settings(seed_base = 2L, smoke = TRUE))
  smoke_later <- run_quietly(prune_settings(seed_base = 3L, smoke = TRUE))
  set_created_at(full, "2025-12-31T00:00:00+00:00") # kept for its full summary, not as the latest
  set_created_at(smoke_earlier, "2026-01-01T00:00:00+00:00")
  set_created_at(smoke_later, "2026-01-02T00:00:00+00:00")

  pruned <- suppressMessages(store$prune())

  expect_identical(pruned$files$path, files_of(smoke_earlier))
})

test_that("prune() stops on a keep that is not run keys or names a run that does not exist", {
  local_results_root()
  run <- run_quietly(prune_settings())
  before <- store$list_files()

  expect_error(store$prune(keep = "not-a-key"), "16 hex characters")
  expect_error(store$prune(keep = 1), "16 hex characters")
  expect_error(store$prune(keep = c(run$run_key, "0123456789abcdef"), dry_run = FALSE), "'0123456789abcdef'")
  expect_identical(store$list_files(), before)
})

test_that("prune() keeps nothing with an empty keep", {
  local_results_root()
  run_quietly(prune_settings())

  expect_identical(nrow(suppressMessages(store$prune(keep = character()))$files), 4L)
})

test_that("prune() stops on a dry_run that is not TRUE or FALSE", {
  local_results_root()

  expect_error(store$prune(keep = character(), dry_run = "no"), "'dry_run' must be TRUE or FALSE")
  expect_error(store$prune(keep = character(), dry_run = NA), "'dry_run' must be TRUE or FALSE")
})

test_that("with SIM_STORE_READ_ONLY=true prune(dry_run = FALSE) stops and deletes nothing; a dry run works", {
  local_results_root()
  run_quietly(prune_settings())
  before <- store$list_files()
  withr::local_envvar(SIM_STORE_READ_ONLY = "true")

  expect_error(store$prune(keep = character(), dry_run = FALSE), "SIM_STORE_READ_ONLY")
  expect_identical(store$list_files(), before)
  expect_identical(nrow(suppressMessages(store$prune(keep = character()))$files), 4L)
})
