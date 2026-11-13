# Method: iterative_fit ----------------------------------------------------------------------
# Huber M-estimate of the shift (treatment - control). Each arm's location is a Huber
# M-estimate with one pooled scale: the MAD of the residuals from the arm medians, kept fixed.
# With an intercept and a treatment dummy the Huber equations split per arm, so this is the
# Huber regression estimate of the shift. The locations are found by iteratively reweighted
# means, starting from the arm medians.
#
# Returns: estimate (location treatment - location control), se (sandwich, per arm, summed),
#   df (n0 + n1 - 2), ci_lower and ci_upper (estimate -/+ t quantile * se, level 1 - alpha),
#   p_value (two-sided t test of shift 0), reject (p_value < alpha), converged, singular.
#   singular = TRUE when no residual of an arm lies within the Huber threshold: the sandwich
#   variance is then undefined, so se, df, ci_lower, ci_upper, p_value and reject are NA.
# Settings:
#   max_iterations  most reweighting steps (default 50)
#   tolerance       relative stopping tolerance (default 1e-8)
#   k               Huber threshold in scale units (default 1.345, 95% efficiency at the normal)
#   max_n           applicability gate: replicates with more than max_n observations in an arm
#                   are skipped_by_config (default Inf, never skip)
# Stopping rule: converged when, after a step, the largest change of an arm's location is below
#   tolerance * scale. When max_iterations steps do not meet it: converged = FALSE, a warning,
#   and the values of the last step.
# Errors (failure rows): an arm without data; a scale of 0 (more than half the residuals are 0).
# ---------------------------------------------------------------------------------------------

huber_weights <- function(standardised, k) {
  pmin(1, k / pmax(abs(standardised), .Machine$double.eps))
}

# The residuals of each arm from its location, in scale units.
standardised_residuals <- function(arms, location, scale) {
  Map(function(y, mu) (y - mu) / scale, arms, location)
}

# Sandwich variance of one arm's Huber location: scale^2 * mean(psi^2) / mean(psi')^2 / n; NA
# when no residual lies within the threshold (mean(psi') = 0).
location_variance <- function(standardised, scale, k) {
  psi <- pmax(-k, pmin(k, standardised))
  slope <- mean(abs(standardised) <= k)
  if (slope == 0) NA_real_ else scale^2 * mean(psi^2) / slope^2 / length(standardised)
}

fit <- function(data, settings) {
  arms <- split(data$y, factor(data$arm, c("control", "treatment")))
  if (any(lengths(arms) == 0L)) {
    stop("iterative_fit needs data in both arms.", call. = FALSE)
  }
  location <- vapply(arms, stats::median, numeric(1L))
  scale <- stats::mad(unlist(standardised_residuals(arms, location, 1)))
  if (!is.finite(scale) || scale <= 0) {
    stop("iterative_fit: the scale estimate (MAD of the residuals) is 0.", call. = FALSE)
  }

  converged <- FALSE
  for (iteration in seq_len(settings$max_iterations)) {
    previous <- location
    weights <- lapply(standardised_residuals(arms, previous, scale), huber_weights, k = settings$k)
    location <- unlist(Map(function(y, w) sum(w * y) / sum(w), arms, weights))
    if (max(abs(location - previous)) < settings$tolerance * scale) {
      converged <- TRUE
      break
    }
  }
  if (!converged) {
    warning("iterative_fit: no convergence within max_iterations = ", settings$max_iterations, ".", call. = FALSE)
  }

  estimate <- unname(location[["treatment"]] - location[["control"]])
  variances <- vapply(standardised_residuals(arms, location, scale), location_variance, numeric(1L),
    scale = scale, k = settings$k
  )
  if (anyNA(variances)) {
    return(list(estimate = estimate, converged = converged, singular = TRUE))
  }
  se <- sqrt(sum(variances))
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
