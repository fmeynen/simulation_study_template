# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: methods ----------------------------------------------------------------------------
# Purpose: the method contract, the registry of methods and run_method(), which turns one
#   method's fits on the data of one scenario into result rows.
#
# Exports:
#   registry() -> named list of method specs, keyed by method name
#   run_method(method, data, settings, alpha, rng_states) -> data.frame, one result row per
#       replicate
#     method: a name in registry(), or a method spec. data: the data of one scenario (all
#     replicates), as returned by generate$generate_scenario(). settings: overrides of the
#     method's defaults (a named list). alpha: the experiment's alpha. rng_states: a list of
#     RNG states (.Random.seed vectors); replicate b uses rng_states[[b]], so it holds at least
#     the largest replicate number in data (the pipeline gives the scenario's analysis states).
#   resolve_settings(method, settings) -> named list
#     The method's defaults merged with the overrides (without alpha), as fit() gets them; the
#     same checks as run_method(). The pipeline puts it in the key of a result unit.
#   result_columns          named character vector: the fixed result columns -> their type
#   results_schema_version  integer; raise by one when result_columns or their meaning change
#   convergence_statuses    character vector: the values of convergence_status, in precedence
#                           order (see Convergence status)
#   convergence_status_version  integer; raise by one when the statuses or their precedence change
#
# Method spec (one sub-folder per method, exporting `spec`):
#   name      the only name used for the method (result column `method`)
#   version   integer; raise by one when a code change alters the method's results
#   defaults  named list of settings; experiments override them
#   fit       function(data, settings) -> named list with any of estimate, se, df, ci_lower,
#             ci_upper, p_value, reject, converged, singular. data holds one replicate;
#             settings are the defaults merged with the overrides, plus settings$alpha.
#   applies   optional applicability gate: function(data, settings) -> TRUE or FALSE, called per
#             replicate before fit(), inside the error boundary. FALSE skips the replicate; an
#             error or any other value gives a failure row. Its threshold is a setting.
#
# Status of a row: "success" (fit() returned), "failure" (fit() raised an error) or
#   "skipped_by_config" (the gate was closed; fit() did not run).
# Convergence status: a row that ran gets the first that applies of
#   error (status "failure") > not_converged (converged FALSE) > converged_singular (singular
#   TRUE) > converged_warning (fit() warned) > converged_ok. A skipped row gets "skipped".
#   converged or singular NA from fit() is no claim. "Converged" means the method met its own
#   stopping rule; each method documents that rule in its header.
#
# Invariants:
#   - Every row has exactly result_columns, in that order and with those types; NA where the
#     method has no value.
#   - alpha is recorded on every row; a method never sets its own alpha.
#   - One error boundary per replicate: an error in applies() or fit() gives a failure row (converged FALSE,
#     the message in error_message, value columns NA) and the other replicates carry on.
#   - Warnings from fit() are muffled and kept in warning_message, joined with "; " (NA if none).
#   - Replicate b's applies() and fit() run with rng_states[[b]] as .Random.seed, so they draw
#     only from its own substream: its rows do not depend on B, on the other replicates in data
#     (a subset of replicates gives the same rows), on other scenarios or on where it runs.
#     The caller's RNG state (.Random.seed) is unchanged afterwards.
#   - time_seconds is the run time of the replicate (gate, fit() and building its row); NA on
#     skipped rows.
# Errors:
#   - Stops on a method name that is not registered, listing the registered names.
#   - Stops on override names that are not in the method's defaults, and on an alpha setting.
#   - Stops when a replicate number in data has no state in rng_states.
#   - Stops when fit() returns a name outside the list above, or a value that is not length 1
#     (a bug in the method, so not a failure row).
#   - Stops when a key or alpha does not have the type of its result column (scenario_id and
#     replicate integer, alpha double).
# Never:
#   - Reads or writes files.
# Tests: tests/testthat/test-method-contract.R
# Add a method: a folder R/methods/<name>/ exporting `spec`, plus one line in registry().
# ---------------------------------------------------------------------------------------------
# nolint end

box::use(
  ./run[run_spec, resolve_spec_settings = resolve_settings],
  ./iterative_fit,
  ./permutation,
  ./welch_t,
  ./wilcoxon,
)

#' @export
box::use(./columns[result_columns, results_schema_version, convergence_statuses, convergence_status_version])

#' @export
registry <- function() {
  list(
    welch_t = welch_t$spec,
    wilcoxon = wilcoxon$spec,
    iterative_fit = iterative_fit$spec,
    permutation = permutation$spec
  )
}

# A method spec, given as itself or by its registry name.
as_spec <- function(method) {
  if (!is.character(method)) {
    return(method)
  }
  specs <- registry()
  if (!method %in% names(specs)) {
    stop("Method '", method, "' is not registered. Registered methods: ",
      paste(names(specs), collapse = ", "), ".",
      call. = FALSE
    )
  }
  specs[[method]]
}

#' @export
run_method <- function(method, data, settings, alpha, rng_states) {
  run_spec(as_spec(method), data, settings, alpha, rng_states)
}

#' @export
resolve_settings <- function(method, settings) {
  resolve_spec_settings(as_spec(method), settings)
}
