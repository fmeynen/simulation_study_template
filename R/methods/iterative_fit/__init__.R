# Method: iterative_fit ----------------------------------------------------------------------
# Huber M-estimate of the shift (treatment - control). Each arm's location is a Huber
# M-estimate with one pooled scale: the MAD of the residuals from the arm medians, kept fixed.
# With an intercept and a treatment dummy the Huber equations split per arm, so this is the
# Huber regression estimate of the shift. The locations are found by iteratively reweighted
# means, starting from the arm medians.
#
# Returns: estimate (location treatment - location control), se (sandwich, per arm, summed),
#   df (n0 + n1 - 2), ci_lower and ci_upper (estimate -/+ t quantile * se, level 1 - alpha),
#   p_value (two-sided t test of shift 0), reject (p_value < alpha), converged, singular = FALSE.
# Settings:
#   max_iterations  most reweighting steps (default 50)
#   tolerance       relative stopping tolerance (default 1e-8)
#   k               Huber threshold in scale units (default 1.345, 95% efficiency at the normal)
#   max_n           applicability gate: replicates with more than max_n observations in an arm
#                   are skipped_by_config (default Inf, never skip)
# Stopping rule: converged when, after a step, the largest change of an arm's location is below
#   tolerance * scale. When max_iterations steps do not meet it: converged = FALSE, a warning,
#   and the values of the last step.
# Errors: a scale of 0 (more than half the residuals are 0) stops the fit: a failure row.
# ---------------------------------------------------------------------------------------------

huber_weights <- function(residuals, k) {
  pmin(1, k / pmax(abs(residuals), .Machine$double.eps))
}

# Sandwich variance of one arm's Huber location: scale^2 * mean(psi^2) / mean(psi')^2 / n.
location_variance <- function(standardised, scale, k) {
  psi <- pmax(-k, pmin(k, standardised))
  slope <- mean(abs(standardised) <= k)
  scale^2 * mean(psi^2) / slope^2 / length(standardised)
}

fit <- function(data, settings) {
  arms <- split(data$y, factor(data$arm, c("control", "treatment")))
  location <- vapply(arms, stats::median, numeric(1L))
  scale <- stats::mad(unlist(Map(`-`, arms, location)))
  if (!is.finite(scale) || scale <= 0) {
    stop("iterative_fit: the scale estimate (MAD of the residuals) is 0.", call. = FALSE)
  }

  converged <- FALSE
  for (iteration in seq_len(settings$max_iterations)) {
    previous <- location
    location <- vapply(names(arms), function(arm) {
      weights <- huber_weights((arms[[arm]] - previous[[arm]]) / scale, settings$k)
      sum(weights * arms[[arm]]) / sum(weights)
    }, numeric(1L))
    if (max(abs(location - previous)) < settings$tolerance * scale) {
      converged <- TRUE
      break
    }
  }
  if (!converged) {
    warning("iterative_fit: no convergence within max_iterations = ", settings$max_iterations, ".", call. = FALSE)
  }

  variance <- sum(vapply(names(arms), function(arm) {
    location_variance((arms[[arm]] - location[[arm]]) / scale, scale, settings$k)
  }, numeric(1L)))
  estimate <- unname(location[["treatment"]] - location[["control"]])
  se <- sqrt(variance)
  df <- length(data$y) - 2
  p_value <- 2 * stats::pt(-abs(estimate / se), df)
  half_width <- stats::qt(1 - settings$alpha / 2, df) * se
  list(
    estimate = estimate,
    se = se,
    df = df,
    ci_lower = estimate - half_width,
    ci_upper = estimate + half_width,
    p_value = p_value,
    reject = p_value < settings$alpha,
    converged = converged,
    singular = FALSE
  )
}

applies <- function(data, settings) {
  max(table(data$arm)) <= settings$max_n
}

#' @export
spec <- list(
  name = "iterative_fit",
  version = 1L,
  defaults = list(max_iterations = 50L, tolerance = 1e-8, k = 1.345, max_n = Inf),
  fit = fit,
  applies = applies
)
