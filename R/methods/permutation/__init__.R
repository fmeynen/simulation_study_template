# Method: permutation ------------------------------------------------------------------------
# Two-sample permutation test of the mean difference (treatment - control). Each permutation
# draws the treatment labels at random (sample.int()), so the method draws random numbers: it
# draws from the replicate's analysis RNG substream, which run_method() sets, and its rows are
# reproducible. An example of a method that draws (imputation, bootstrap, permutation tests).
#
# Returns: estimate (mean treatment - mean control, observed), p_value (two-sided: (1 + number of
#   permutations with |difference| >= |observed|) / (1 + n_permutations)), reject (p_value <
#   alpha), converged = TRUE, singular = FALSE. se, df, ci_lower and ci_upper stay NA.
# Settings:
#   n_permutations  the number of random permutations (default 199); the p-value is on the
#                   1 / (1 + n_permutations) grid
# Stopping rule: a fixed number of permutations, so every fit counts as converged.
# Errors: stops (a failure row) when an arm has no data.
# ---------------------------------------------------------------------------------------------

fit <- function(data, settings) {
  in_treatment <- data$arm == "treatment"
  n_treatment <- sum(in_treatment)
  n <- length(data$y)
  if (n_treatment == 0L || n_treatment == n) {
    stop("permutation needs data in both arms.", call. = FALSE)
  }
  total <- sum(data$y)
  difference <- function(treatment_sum) {
    treatment_sum / n_treatment - (total - treatment_sum) / (n - n_treatment)
  }
  observed <- difference(sum(data$y[in_treatment]))
  permuted <- vapply(seq_len(settings$n_permutations), function(i) {
    difference(sum(data$y[sample.int(n, n_treatment)]))
  }, numeric(1L))
  # A small tolerance, so permutations that tie with the observed difference count as extreme.
  extreme <- sum(abs(permuted) >= abs(observed) * (1 - 1e-12))
  p_value <- (1 + extreme) / (1 + settings$n_permutations)
  list(
    estimate = observed,
    p_value = p_value,
    reject = p_value < settings$alpha,
    converged = TRUE,
    singular = FALSE
  )
}

#' @export
spec <- list(
  name = "permutation",
  version = 1L,
  defaults = list(n_permutations = 199L),
  fit = fit
)
