# The toy data-generating model: two arms of size n, normal or lognormal, with a location shift.

draw_replicate <- function(scenario, b) {
  n <- scenario$n
  draw <- switch(scenario$distribution,
    normal = function() stats::rnorm(n),
    lognormal = function() exp(stats::rnorm(n))
  )
  control <- draw()
  treatment <- draw() + scenario$effect
  data.frame(
    scenario_id = scenario$scenario_id,
    replicate = as.integer(b),
    arm = rep(c("control", "treatment"), each = n),
    y = c(control, treatment)
  )
}

# Draws replicate b with rng_states[[b]] as the RNG state. withr restores the caller's state.
generate_scenario <- function(scenario, B, rng_states) {
  if (length(rng_states) != B) {
    stop("generate_scenario() needs one RNG state per replicate: got ", length(rng_states),
      " for B = ", B, ".",
      call. = FALSE
    )
  }
  replicates <- withr::with_preserve_seed(
    lapply(seq_len(B), function(b) {
      assign(".Random.seed", rng_states[[b]], envir = globalenv()) # nolint: object_name_linter.
      draw_replicate(scenario, b)
    })
  )
  data <- do.call(rbind, replicates)
  rownames(data) <- NULL
  data
}
