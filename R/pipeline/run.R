# run_experiment(): checks the settings, then generates, analyses and aggregates, one batch of
# scenarios at a time, in serial or on a PSOCK cluster, reusing stored data and units; saves the
# run and returns its handle. Only this (the main) process writes to the store.

box::use(
  R/aggregate,
  R/generate,
  R/methods,
  R/scenarios,
  R/store,
  ./cluster[default_n_cores, map_tasks, start_cluster],
  ./rng[replicate_states, rng_scheme_version],
)

required_settings <- c("name", "grid", "B", "seed_base", "methods", "alpha")
optional_settings <- c("method_settings", "smoke", "parallel", "n_cores")

quote_names <- function(x) {
  paste0("'", x, "'", collapse = ", ")
}

is_whole <- function(x) {
  is.numeric(x) && length(x) == 1L && is.finite(x) && x == round(x)
}

check_registered <- function(method_names) {
  unregistered <- setdiff(method_names, names(methods$registry()))
  if (length(unregistered) > 0L) {
    stop(
      "Method(s) not registered: ", quote_names(unregistered),
      ". Registered methods: ", quote_names(names(methods$registry())), ".",
      call. = FALSE
    )
  }
}

check_settings <- function(settings) {
  missing <- setdiff(required_settings, names(settings))
  if (length(missing) > 0L) {
    stop("Missing setting(s): ", quote_names(missing), ".", call. = FALSE)
  }
  unknown <- setdiff(names(settings), c(required_settings, optional_settings))
  if (length(unknown) > 0L) {
    stop(
      "Unknown setting(s): ", quote_names(unknown),
      ". Known settings: ", quote_names(c(required_settings, optional_settings)), ".",
      call. = FALSE
    )
  }
  if (!is_whole(settings$B) || settings$B < 1) stop("Setting 'B' must be a positive whole number.", call. = FALSE)
  if (!is_whole(settings$seed_base)) stop("Setting 'seed_base' must be a whole number.", call. = FALSE)
  alpha <- settings$alpha
  if (!is.numeric(alpha) || length(alpha) != 1L || !(alpha > 0 && alpha < 1)) {
    stop("Setting 'alpha' must be one number between 0 and 1.", call. = FALSE)
  }
  if ("smoke" %in% names(settings) && !(isTRUE(settings$smoke) || isFALSE(settings$smoke))) {
    stop("Setting 'smoke' must be TRUE or FALSE.", call. = FALSE)
  }
  duplicate_methods <- unique(settings$methods[duplicated(settings$methods)])
  if (length(duplicate_methods) > 0L) {
    stop("Duplicate method(s) in settings$methods: ", quote_names(duplicate_methods), ".", call. = FALSE)
  }
  check_registered(settings$methods)
  if ("parallel" %in% names(settings) && !(isTRUE(settings$parallel) || isFALSE(settings$parallel))) {
    stop("Setting 'parallel' must be TRUE or FALSE.", call. = FALSE)
  }
  if ("n_cores" %in% names(settings) && !(is_whole(settings$n_cores) && settings$n_cores >= 1)) {
    stop("Setting 'n_cores' must be a positive whole number.", call. = FALSE)
  }
  unused <- setdiff(names(settings$method_settings), settings$methods)
  if (length(unused) > 0L) {
    stop("method_settings for method(s) not in settings$methods: ", quote_names(unused), ".", call. = FALSE)
  }
}

# The versions in the run key: those of the requested methods only, so registering a new method
# changes no existing key. Method settings are resolved before keying, matching unit_key().
run_versions <- function(settings) {
  check_registered(settings$methods)
  specs <- methods$registry()[settings$methods]
  method_versions <- lapply(names(specs), function(method) {
    overrides <- settings$method_settings[[method]]
    if (is.null(overrides)) overrides <- list()
    list(
      version = specs[[method]]$version,
      settings = methods$resolve_settings(specs[[method]], overrides)
    )
  })
  names(method_versions) <- names(specs)
  list(
    methods = method_versions,
    generator = generate$version,
    data_schema = generate$data_schema_version,
    results_schema = methods$results_schema_version,
    convergence_status = methods$convergence_status_version,
    aggregation = aggregate$aggregation_version,
    rng_scheme = rng_scheme_version
  )
}

# The schema versions of each stored stage: part of its keys and recorded in the index.
generated_schema_versions <- function() {
  list(data_schema = generate$data_schema_version, rng_scheme = rng_scheme_version)
}

unit_schema_versions <- function() {
  list(
    results_schema = methods$results_schema_version,
    convergence_status = methods$convergence_status_version,
    rng_scheme = rng_scheme_version
  )
}

# The key of a scenario's generated data: everything its draws depend on.
generated_key <- function(scenario, settings) {
  c(
    list(
      scenario = as.list(scenario),
      seed_base = settings$seed_base,
      B = settings$B,
      generator = generate$name,
      generator_version = generate$version
    ),
    generated_schema_versions()
  )
}

# The key of a result unit (scenario x method): everything its rows depend on.
unit_key <- function(scenario_key, spec, overrides, settings) {
  c(
    list(
      scenario_key = scenario_key,
      method = spec$name,
      settings = methods$resolve_settings(spec, overrides),
      method_version = spec$version,
      alpha = settings$alpha
    ),
    unit_schema_versions()
  )
}

# The plan of one scenario, made in the main process: its keys, the lookup of each unit and, when
# a unit has to be computed, the task for compute_task() (else task is NULL). The generated data
# is looked up only when a unit has to be computed.
plan_scenario <- function(scenario, settings, specs) {
  key <- generated_key(scenario, settings)
  scenario_key <- store$hash_key(key)
  units <- lapply(settings$methods, function(method) {
    spec <- specs[[method]]
    overrides <- settings$method_settings[[method]]
    if (is.null(overrides)) overrides <- list()
    key <- unit_key(scenario_key, spec, overrides, settings)
    list(method = method, spec = spec, overrides = overrides, key = key, found = store$lookup("unit", key, method))
  })
  missing <- Filter(function(unit) !is.na(unit$found$reason), units)
  task <- NULL
  if (length(missing) > 0L) {
    generated <- store$lookup("generated", key, generate$name)
    found <- is.na(generated$reason)
    B <- as.integer(settings$B)
    states <- function(stage) replicate_states(settings$seed_base, scenario$scenario_id, stage, B)
    task <- list(
      scenario = scenario,
      B = B,
      alpha = settings$alpha,
      generated_path = if (found) generated$path else NULL,
      generation_states = if (found) NULL else states("generation"),
      analysis_states = states("analysis"),
      methods = lapply(missing, function(unit) list(name = unit$method, overrides = unit$overrides))
    )
  }
  list(scenario = scenario, key = key, scenario_key = scenario_key, units = units, task = task)
}

# Stores what compute_task() returned for a scenario (computed is NULL when nothing was computed)
# and reads its reused units. -> list(rows, units): its result rows and its units table.
store_scenario <- function(plan, computed) {
  if (!is.null(computed$data)) {
    store$cached(
      "generated", plan$key,
      compute = function() computed$data,
      source = generate$name, source_version = generate$version,
      schema_versions = generated_schema_versions(), time_seconds = computed$data_seconds
    )
  }
  parts <- lapply(plan$units, function(unit) {
    if (is.na(unit$found$reason)) {
      start <- proc.time()[["elapsed"]]
      rows <- readRDS(unit$found$path)
      stored <- c(unit$found, list(status = "skipped_existing"))
      elapsed <- proc.time()[["elapsed"]] - start
    } else {
      result <- computed$units[[unit$method]]
      stored <- store$cached(
        "unit", unit$key,
        compute = function() result$rows,
        source = unit$method, source_version = unit$spec$version,
        schema_versions = unit_schema_versions(), time_seconds = result$seconds
      )
      rows <- stored$value
      elapsed <- result$seconds
    }
    units <- data.frame(
      scenario_id = as.integer(plan$scenario$scenario_id),
      method = unit$method,
      method_version = as.integer(unit$spec$version),
      status = if (stored$status == "computed") "success" else "skipped_existing",
      n_replicates = nrow(rows),
      n_failures = sum(rows$status == "failure"),
      time_seconds = elapsed,
      scenario_key = plan$scenario_key,
      unit_key = stored$key,
      unit_path = stored$relative_path
    )
    list(rows = rows, units = units)
  })
  list(
    rows = do.call(rbind, lapply(parts, `[[`, "rows")),
    units = do.call(rbind, lapply(parts, `[[`, "units"))
  )
}

# Scenarios per batch: each batch is planned, computed and stored before the next starts, so an
# interrupted run loses at most one batch. In parallel, several scenarios per worker balance the
# load.
batch_size <- function(parallel, n_cores) {
  if (parallel) 4L * n_cores else 1L
}

run_experiment <- function(settings) {
  check_settings(settings)
  grid <- settings$grid
  scenarios$validate_grid(grid)
  versions <- run_versions(settings)
  specs <- methods$registry()

  cluster <- NULL
  n_cores <- 1L
  if (isTRUE(settings$parallel)) {
    n_cores <- if (is.null(settings$n_cores)) default_n_cores() else as.integer(settings$n_cores)
    n_cores <- min(n_cores, nrow(grid))
    message(settings$name, ": starting ", n_cores, " worker(s)")
    cluster <- start_cluster(n_cores)
    on.exit(parallel::stopCluster(cluster), add = TRUE)
  }

  n_scenarios <- nrow(grid)
  rows <- seq_len(n_scenarios)
  batches <- split(rows, ceiling(rows / batch_size(!is.null(cluster), n_cores)))
  parts <- vector("list", n_scenarios)
  for (batch in batches) {
    for (i in batch) {
      message(settings$name, ": scenario ", i, "/", n_scenarios, " (scenario_id ", grid$scenario_id[i], ")")
    }
    plans <- lapply(batch, function(i) plan_scenario(grid[i, ], settings, specs))
    todo <- which(!vapply(plans, function(plan) is.null(plan$task), logical(1L)))
    computed <- vector("list", length(plans))
    computed[todo] <- map_tasks(lapply(plans[todo], `[[`, "task"), cluster)
    for (j in seq_along(batch)) {
      parts[[batch[[j]]]] <- store_scenario(plans[[j]], computed[[j]])
    }
  }
  results <- do.call(rbind, lapply(parts, `[[`, "rows"))
  rownames(results) <- NULL
  units <- do.call(rbind, lapply(parts, `[[`, "units"))
  rownames(units) <- NULL

  aggregation <- aggregate$aggregate_results(results, grid, settings$alpha)
  saved <- store$save_run(settings, versions, units, results, aggregation)
  message(
    settings$name, ": done, ", n_scenarios, " scenario(s) x ", length(settings$methods), " method(s), B = ",
    settings$B, ". Run key ", saved$run_key, ", run folder ", saved$run_dir, ". Aggregation table:\n",
    paste(utils::capture.output(print(aggregation)), collapse = "\n")
  )
  invisible(c(saved, list(results = results, aggregation = aggregation)))
}
