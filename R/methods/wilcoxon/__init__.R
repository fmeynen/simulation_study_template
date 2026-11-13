# Method: wilcoxon ---------------------------------------------------------------------------
# Wilcoxon rank-sum test of treatment vs control (stats::wilcox.test(), two-sided; exact p-value
# for small samples without ties, the normal approximation with continuity correction otherwise).
#
# Returns: p_value (two-sided), reject (p_value < alpha), converged = TRUE, singular = FALSE.
#   A test decision only: estimate, se, df, ci_lower and ci_upper stay NA.
# Settings: none.
# Stopping rule: closed form, so every fit counts as converged. Ties give stats' warning (no
#   exact p-value), so such rows are converged_warning.
# ---------------------------------------------------------------------------------------------

fit <- function(data, settings) {
  treatment <- data$y[data$arm == "treatment"]
  control <- data$y[data$arm == "control"]
  test <- stats::wilcox.test(treatment, control, alternative = "two.sided")
  list(
    p_value = test$p.value,
    reject = test$p.value < settings$alpha,
    converged = TRUE,
    singular = FALSE
  )
}

#' @export
spec <- list(
  name = "wilcoxon",
  version = 1L,
  defaults = list(),
  fit = fit
)
