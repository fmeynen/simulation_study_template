# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: generate ---------------------------------------------------------------------------
# Purpose: generates the data of one scenario (toy study: two arms of size n from a normal or
#   lognormal distribution, the treatment arm shifted by effect).
#
# Exports:
#   generate_scenario(scenario, B, rng_states) -> data.frame
#     scenario: one row of a scenario grid. rng_states: a list of B .Random.seed states, one per
#     replicate (the pipeline derives them). Returns the data in long format with the columns
#     scenario_id (integer), replicate (integer, 1..B), arm ("control", "treatment"), y (double).
#   name                 the generator's name ("toy"); names its folder of stored generated data
#   version              integer; raise by one when a change alters the generated data
#   data_schema_version  integer; raise by one when the columns or their meaning change
#
# Model (toy study):
#   normal:    control ~ N(0, 1),      treatment ~ N(0, 1) + effect
#   lognormal: control ~ exp(N(0, 1)), treatment ~ exp(N(0, 1)) + effect
#   So effect is the true difference in means (treatment - control).
#
# Invariants:
#   - Replicate b is drawn with rng_states[[b]] only, so its draws do not depend on B or on the
#     other replicates. Within a replicate the control arm is drawn first.
#   - The caller's RNG state (.Random.seed) is unchanged afterwards.
# Errors:
#   - Stops when length(rng_states) != B.
# Never:
#   - Reads or writes files; derives RNG streams (the pipeline does that).
# Tests: tests/testthat/test-generate.R
# ---------------------------------------------------------------------------------------------
# nolint end

#' @export
box::use(./toy[generate_scenario])

#' @export
name <- "toy"

#' @export
version <- 1L

#' @export
data_schema_version <- 1L
