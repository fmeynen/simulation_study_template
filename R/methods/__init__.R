# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: methods ----------------------------------------------------------------------------
# Purpose: the method contract, the registry of methods and run_method(), which turns one
#   method's fits on the data of one scenario into result rows.
#
# Exports:
#   registry() -> named list of method specs, keyed by method name
#   run_method(method, data, settings, alpha) -> data.frame, one result row per replicate
#     method: a name in registry(), or a method spec. data: the data of one scenario (all
#     replicates), as returned by generate$generate_scenario(). settings: overrides of the
#     method's defaults (a named list). alpha: the experiment's alpha.
#   result_columns          named character vector: the fixed result columns -> their type
#   results_schema_version  integer; raise by one when result_columns or their meaning change
#
# Method spec (one sub-folder per method, exporting `spec`):
#   name      the only name used for the method (result column `method`)
#   version   integer; raise by one when a code change alters the method's results
#   defaults  named list of settings; experiments override them
#   fit       function(data, settings) -> named list with any of estimate, se, df, ci_lower,
#             ci_upper, p_value, reject, converged, singular. data holds one replicate;
#             settings are the defaults merged with the overrides, plus settings$alpha.
#
# Invariants:
#   - Every row has exactly result_columns, in that order and with those types; NA where the
#     method has no value.
#   - alpha is recorded on every row; a method never sets its own alpha.
#   - Not built yet (issue #4): the failure row for errors in fit(), warnings, skipped_by_config
#     and the convergence-status precedence. Until then every row has status "success" and
#     convergence_status "converged_ok", and an error in fit() stops run_method().
# Errors:
#   - Stops on a method name that is not registered, listing the registered names.
#   - Stops on override names that are not in the method's defaults, and on an alpha setting.
#   - Stops when fit() returns a name outside the list above, or a value that is not length 1.
# Never:
#   - Reads or writes files.
# Tests: tests/testthat/test-method-contract.R
# Add a method: a folder R/methods/<name>/ exporting `spec`, plus one line in registry().
# ---------------------------------------------------------------------------------------------
# nolint end

box::use(
  ./run[run_spec],
  ./welch_t,
)

#' @export
box::use(./columns[result_columns, results_schema_version])

#' @export
registry <- function() {
  list(
    welch_t = welch_t$spec
  )
}

#' @export
run_method <- function(method, data, settings, alpha) {
  if (is.character(method)) {
    specs <- registry()
    if (!method %in% names(specs)) {
      stop("Method '", method, "' is not registered. Registered methods: ",
        paste(names(specs), collapse = ", "), ".",
        call. = FALSE
      )
    }
    method <- specs[[method]]
  }
  run_spec(method, data, settings, alpha)
}
