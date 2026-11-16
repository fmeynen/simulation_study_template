# run_experiment(): checks the settings, then generates, analyses and aggregates, one scenario
# at a time, in serial, reusing stored data and units; saves the run and returns its handle.

box::use(
  R/aggregate,
  R/generate,
  R/methods,
  R/scenarios,
  R/store,
  ./rng[replicate_states, rng_scheme_version],
)

required_settings <- c("name", "grid", "B", "seed_base", "methods", "alpha")
optional_settings <- c("method_settings", "smoke")

quote_names <- function(x) {
  paste0("'", x, "'", collapse = ", ")
}

is_whole <- function(x) {
  is.numeric(x) && length(x) == 1L && is.finite(x) && x == round(x)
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
  unregistered <- setdiff(settings$methods, names(methods$registry()))
  if (length(unregistered) > 0L) {
    stop(
      "Method(s) not registered: ", quote_names(unregistered),
      ". Registered methods: ", quote_names(names(methods$registry())), ".",
      call. = FALSE
    )
  }
  unused <- setdiff(names(settings$method_settings), settings$methods)
  if (length(unused) > 0L) {
    stop("method_settings for method(s) not in settings$methods: ", quote_names(unused), ".", call. = FALSE)
  }
}

# The versions in the run key: those of the requested methods only, so registering a new method
# changes no existing key.
run_versions <- function(settings) {
  specs <- methods$registry()[settings$methods]
  list(
    methods = lapply(specs, function(spec) spec$version),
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

# The data of a scenario, through the store. Called only when a unit has to be computed, so a
# rerun that reuses every unit never reads the generated data.
scenario_data <- function(scenario, settings, key) {
  B <- as.integer(settings$B)
  store$cached(
    "generated", key,
    compute = function() {
      states <- replicate_states(settings$seed_base, scenario$scenario_id, "generation", B)
      generate$generate_scenario(scenario, B, states)
    },
    source = generate$name, source_version = generate$version,
    schema_versions = generated_schema_versions()
  )$value
}

# The result rows of one scenario and its units table (one row per method).
run_scenario <- function(scenario, settings) {
  key <- generated_key(scenario, settings)
  scenario_key <- store$hash_key(key)
  data <- NULL
  get_data <- function() {
    if (is.null(data)) data <<- scenario_data(scenario, settings, key)
    data
  }
  specs <- methods$registry()
  parts <- lapply(settings$methods, function(method) {
    spec <- specs[[method]]
    overrides <- settings$method_settings[[method]]
    if (is.null(overrides)) overrides <- list()
    start <- proc.time()[["elapsed"]]
    stored <- store$cached(
      "unit", unit_key(scenario_key, spec, overrides, settings),
      compute = function() methods$run_method(spec, get_data(), overrides, settings$alpha),
      source = method, source_version = spec$version,
      schema_versions = unit_schema_versions()
    )
    elapsed <- proc.time()[["elapsed"]] - start
    rows <- stored$value
    unit <- data.frame(
      scenario_id = as.integer(scenario$scenario_id),
      method = method,
      method_version = as.integer(spec$version),
      status = if (stored$status == "computed") "success" else "skipped_existing",
      n_replicates = nrow(rows),
      n_failures = sum(rows$status == "failure"),
      time_seconds = elapsed,
      scenario_key = scenario_key,
      unit_key = stored$key,
      unit_path = stored$relative_path
    )
    list(rows = rows, unit = unit)
  })
  list(
    rows = do.call(rbind, lapply(parts, `[[`, "rows")),
    units = do.call(rbind, lapply(parts, `[[`, "unit"))
  )
}

run_experiment <- function(settings) {
  check_settings(settings)
  grid <- settings$grid
  scenarios$validate_grid(grid)
  versions <- run_versions(settings)

  n_scenarios <- nrow(grid)
  parts <- vector("list", n_scenarios)
  for (i in seq_len(n_scenarios)) {
    message(settings$name, ": scenario ", i, "/", n_scenarios, " (scenario_id ", grid$scenario_id[i], ")")
    parts[[i]] <- run_scenario(grid[i, ], settings)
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
