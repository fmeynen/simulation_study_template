# run_experiment(): checks the settings, then generates, analyses and aggregates, one scenario
# at a time, in serial and in memory.

box::use(
  R/aggregate,
  R/generate,
  R/methods,
  R/scenarios,
  ./rng[replicate_states],
)

required_settings <- c("name", "grid", "B", "seed_base", "methods", "alpha")
optional_settings <- c("method_settings")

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

run_scenario <- function(scenario, settings) {
  B <- as.integer(settings$B)
  states <- replicate_states(settings$seed_base, scenario$scenario_id, "generation", B)
  data <- generate$generate_scenario(scenario, B, states)
  rows <- lapply(settings$methods, function(method) {
    overrides <- settings$method_settings[[method]]
    methods$run_method(method, data, if (is.null(overrides)) list() else overrides, settings$alpha)
  })
  do.call(rbind, rows)
}

run_experiment <- function(settings) {
  check_settings(settings)
  grid <- settings$grid
  scenarios$validate_grid(grid)

  n_scenarios <- nrow(grid)
  results <- vector("list", n_scenarios)
  for (i in seq_len(n_scenarios)) {
    message(settings$name, ": scenario ", i, "/", n_scenarios, " (scenario_id ", grid$scenario_id[i], ")")
    results[[i]] <- run_scenario(grid[i, ], settings)
  }
  results <- do.call(rbind, results)
  rownames(results) <- NULL

  aggregation <- aggregate$aggregate_results(results, grid, settings$alpha)
  message(
    settings$name, ": done, ", n_scenarios, " scenario(s) x ", length(settings$methods), " method(s), B = ",
    settings$B, ". Aggregation table:\n", paste(utils::capture.output(print(aggregation)), collapse = "\n")
  )
  invisible(list(results = results, aggregation = aggregation))
}
