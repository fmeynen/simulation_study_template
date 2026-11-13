# B L'Ecuyer-CMRG RNG states for tests of generate: substreams 1..B of the stream that
# set.seed(seed) starts. The caller's RNG state is left unchanged.
lecuyer_states <- function(seed, B) {
  state <- withr::with_seed(seed, .Random.seed, .rng_kind = "L'Ecuyer-CMRG", .rng_normal_kind = "Inversion")
  states <- vector("list", B)
  for (b in seq_len(B)) {
    states[[b]] <- state
    state <- parallel::nextRNGSubStream(state)
  }
  states
}
