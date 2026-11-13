# Performance metrics per scenario x method, and the checks of their inputs.

required_results <- c("scenario_id", "method", "estimate", "ci_lower", "ci_upper", "reject", "alpha", "status")
required_scenarios <- c("scenario_id", "effect")

check_columns <- function(data, required, what) {
  missing <- setdiff(required, names(data))
  if (length(missing) > 0L) {
    stop("Missing column(s) in the ", what, ": ", paste0("'", missing, "'", collapse = ", "), ".", call. = FALSE)
  }
}

check_alpha <- function(results, alpha) {
  alphas <- unique(results$alpha)
  if (length(alphas) > 1L) {
    stop("The results hold more than one alpha (", paste(alphas, collapse = ", "), "); aggregate them apart.",
      call. = FALSE
    )
  }
  if (length(alphas) == 1L && !isTRUE(all.equal(alphas, alpha))) {
    stop("The results were made with alpha = ", alphas, ", not alpha = ", alpha, ".", call. = FALSE)
  }
}

# The mean of the values that are there; NA when there are none.
mean_or_na <- function(x) {
  x <- x[!is.na(x)]
  if (length(x) == 0L) NA_real_ else mean(x)
}

group_metrics <- function(rows, effect) {
  counted <- rows[rows$status != "failure", ]
  deviation <- counted$estimate - effect
  covered <- counted$ci_lower <= effect & effect <= counted$ci_upper
  rejection_rate <- mean_or_na(as.numeric(counted$reject))
  data.frame(
    scenario_id = rows$scenario_id[1L],
    method = rows$method[1L],
    n_replicates = nrow(rows),
    bias = mean_or_na(deviation),
    mse = mean_or_na(deviation^2),
    coverage = mean_or_na(as.numeric(covered)),
    type_i_error = if (effect == 0) rejection_rate else NA_real_,
    power = if (effect != 0) rejection_rate else NA_real_
  )
}

aggregate_results <- function(results, scenarios, alpha) {
  check_columns(results, required_results, "results")
  check_columns(scenarios, required_scenarios, "scenarios")
  check_alpha(results, alpha)

  unknown <- setdiff(results$scenario_id, scenarios$scenario_id)
  if (length(unknown) > 0L) {
    stop("The results hold scenario_id(s) not in the scenarios: ", paste(unknown, collapse = ", "), ".", call. = FALSE)
  }

  method_order <- unique(results$method)
  groups <- split(results, list(results$scenario_id, factor(results$method, method_order)), drop = TRUE)
  metrics <- do.call(rbind, lapply(groups, function(rows) {
    group_metrics(rows, scenarios$effect[match(rows$scenario_id[1L], scenarios$scenario_id)])
  }))
  metrics <- metrics[order(metrics$scenario_id, match(metrics$method, method_order)), ]

  # The scenario columns first, so the table reads without a join.
  scenario_columns <- scenarios[match(metrics$scenario_id, scenarios$scenario_id), , drop = FALSE]
  aggregation <- cbind(scenario_columns, metrics[, setdiff(names(metrics), "scenario_id")])
  rownames(aggregation) <- NULL
  aggregation
}
