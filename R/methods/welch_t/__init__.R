# Method: welch_t ----------------------------------------------------------------------------
# Welch's two-sample t-test of treatment vs control (unequal variances, stats::t.test()).
#
# Returns: estimate (mean treatment - mean control), se, df (Welch-Satterthwaite), ci_lower and
#   ci_upper (two-sided 1 - alpha interval), p_value (two-sided), reject (p_value < alpha),
#   converged = TRUE, singular = FALSE.
# Settings: none.
# Stopping rule: closed form, so every fit counts as converged.
# ---------------------------------------------------------------------------------------------

fit <- function(data, settings) {
  treatment <- data$y[data$arm == "treatment"]
  control <- data$y[data$arm == "control"]
  test <- stats::t.test(treatment, control, var.equal = FALSE, conf.level = 1 - settings$alpha)
  list(
    estimate = unname(test$estimate[1L] - test$estimate[2L]),
    se = test$stderr,
    df = unname(test$parameter),
    ci_lower = test$conf.int[1L],
    ci_upper = test$conf.int[2L],
    p_value = test$p.value,
    reject = test$p.value < settings$alpha,
    converged = TRUE,
    singular = FALSE
  )
}

#' @export
spec <- list(
  name = "welch_t",
  version = 1L,
  defaults = list(),
  fit = fit
)
