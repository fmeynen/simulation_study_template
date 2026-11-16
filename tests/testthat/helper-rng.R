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

# The RNG states for methods$run_method() on data: replicate b gets state b, for b in 1..the
# largest replicate number in data.
replicate_rng_states <- function(data, seed = 1L) {
  lecuyer_states(seed, max(data$replicate))
}

# A method whose fit() draws: its estimate is one stats::rnorm() draw, so it shows which RNG state
# fit() ran with. Not registered; tests pass it to methods$run_method() as a spec.
drawing_spec <- list(
  name = "drawing",
  version = 1L,
  defaults = list(),
  fit = function(data, settings) list(estimate = stats::rnorm(1L))
)

# The first draw of stats::rnorm() from each of states, leaving the caller's RNG state unchanged.
first_draws <- function(states) {
  withr::with_preserve_seed(vapply(states, function(state) {
    assign(".Random.seed", state, envir = globalenv()) # nolint: object_name_linter.
    stats::rnorm(1L)
  }, numeric(1L)))
}

# The RNG states of replicates 1..B of one scenario and stage, derived from the scheme documented
# in the pipeline header (independently of the pipeline's code): set.seed(seed_base) with
# L'Ecuyer-CMRG gives the base state; scenario s owns stream 2 * (s - 1) + 1 (generation) and
# 2 * (s - 1) + 2 (analysis); replicate b uses substream b of it.
scheme_states <- function(seed_base, scenario_id, stage, B) {
  state <- withr::with_seed(seed_base, .Random.seed,
    .rng_kind = "L'Ecuyer-CMRG", .rng_normal_kind = "Inversion", .rng_sample_kind = "Rejection"
  )
  n_streams <- 2L * (scenario_id - 1L) + switch(stage, generation = 1L, analysis = 2L)
  for (i in seq_len(n_streams)) state <- parallel::nextRNGStream(state)
  states <- vector("list", B)
  for (b in seq_len(B)) {
    states[[b]] <- state
    state <- parallel::nextRNGSubStream(state)
  }
  states
}
