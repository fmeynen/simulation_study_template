# compute_task(): the computing part of one scenario, run on a PSOCK worker or, in serial, in the
# main process. It never writes: it returns what it computed and the main process stores it.

box::use(
  R/generate,
  R/methods,
  ./rng[replicate_states],
)

elapsed_since <- function(start) {
  proc.time()[["elapsed"]] - start
}

# task: list(scenario (a grid row), seed_base, B, alpha, generated_path (the stored generated
# data, or NULL to generate it), analysis_states (the scenario's analysis RNG states, one per
# replicate), methods (list of list(name, overrides))).
# -> list(data (NULL when read from generated_path), data_seconds, units (named by method:
#    list(rows, seconds)))
compute_task <- function(task) {
  tryCatch(compute(task), error = function(e) {
    stop("scenario_id ", task$scenario$scenario_id, ": ", conditionMessage(e), call. = FALSE)
  })
}

compute <- function(task) {
  start <- proc.time()[["elapsed"]]
  if (is.null(task$generated_path)) {
    B <- as.integer(task$B)
    states <- replicate_states(task$seed_base, task$scenario$scenario_id, "generation", B)
    data <- generate$generate_scenario(task$scenario, B, states)
    generated <- data
  } else {
    data <- readRDS(task$generated_path)
    generated <- NULL
  }
  data_seconds <- elapsed_since(start)

  specs <- methods$registry()
  units <- lapply(task$methods, function(method) {
    start <- proc.time()[["elapsed"]]
    rows <- methods$run_method(specs[[method$name]], data, method$overrides, task$alpha, task$analysis_states)
    list(rows = rows, seconds = elapsed_since(start))
  })
  names(units) <- vapply(task$methods, function(method) method$name, character(1L))
  list(data = generated, data_seconds = data_seconds, units = units)
}
