# load_results(): finds a run by the run key of the given settings and reads it from the store.

box::use(
  R/pipeline,
  R/store,
)

levels <- c("summary", "replicate")

load_results <- function(experiment, settings, level = "summary") {
  if (!identical(settings$name, experiment)) {
    stop(
      "The settings are those of experiment '", paste(settings$name, collapse = " "), "', not of '",
      paste(experiment, collapse = " "), "'.",
      call. = FALSE
    )
  }
  if (!(is.character(level) && length(level) == 1L && level %in% levels)) {
    stop(
      "'level' must be one of ", paste0("'", levels, "'", collapse = ", "), "; got ",
      paste(deparse(level), collapse = " "), ".",
      call. = FALSE
    )
  }
  key <- store$run_key(settings, pipeline$run_versions(settings))
  if (level == "summary") {
    return(store$load_summary(experiment, key, smoke = isTRUE(settings$smoke)))
  }
  combined <- store$load_run(experiment, key)$combined
  with_scenario_columns(combined$results, combined$grid)
}

# The result rows with the grid's scenario columns in front.
with_scenario_columns <- function(results, grid) {
  parameters <- grid[match(results$scenario_id, grid$scenario_id), setdiff(names(grid), "scenario_id"), drop = FALSE]
  out <- cbind(
    results["scenario_id"],
    parameters,
    results[setdiff(names(results), "scenario_id")]
  )
  rownames(out) <- NULL
  out
}
