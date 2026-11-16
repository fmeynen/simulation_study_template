# RNG streams (L'Ecuyer-CMRG). set.seed(seed_base) gives the base state. Scenario s owns
# streams 2 * (s - 1) + 1 (generation) and 2 * (s - 1) + 2 (analysis), counted with
# parallel::nextRNGStream() from the base state; replicate b uses substream b of that stream
# (b - 1 calls of parallel::nextRNGSubStream()). Streams follow scenario_id, not the row position.

stages <- c(generation = 1L, analysis = 2L)

base_state <- function(seed_base) {
  withr::with_seed(
    seed_base,
    get(".Random.seed", envir = globalenv()),
    .rng_kind = "L'Ecuyer-CMRG", .rng_normal_kind = "Inversion", .rng_sample_kind = "Rejection"
  )
}

# The RNG states of replicates 1..B of one scenario and stage, as a list of .Random.seed vectors.
# Finding the streams of scenario s steps through 2s streams from the base state, so a run's cost
# of finding streams grows with the square of the grid size: fine at realistic sizes. The main
# process does it, one scenario at a time (plan_scenario()).
replicate_states <- function(seed_base, scenario_id, stage, B) {
  state <- base_state(seed_base)
  for (i in seq_len(length(stages) * (scenario_id - 1L) + stages[[stage]])) {
    state <- parallel::nextRNGStream(state)
  }
  states <- vector("list", B)
  for (b in seq_len(B)) {
    states[[b]] <- state
    state <- parallel::nextRNGSubStream(state)
  }
  states
}

# Raise by one when a change to the scheme above alters which draws a replicate gets.
rng_scheme_version <- 1L
