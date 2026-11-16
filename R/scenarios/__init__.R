# nolint start: commented_code_linter. The interface header below reads like code on purpose.
# Module: scenarios --------------------------------------------------------------------------
# Purpose: builds and checks the scenario grid: one row per scenario, numbered by scenario_id.
#
# Exports:
#   build_grid(...) -> data.frame
#     Named arguments, one vector of values per grid column; returns every combination (the
#     first argument varies fastest), with scenario_id = 1..k as the first column.
#   bind_grids(...) -> data.frame
#     Appends grids in order and numbers the scenarios 1..k, so the scenario_ids of earlier grids
#     stay the same.
#   validate_grid(grid) -> grid (invisibly)
#
# Grid columns (toy study; change them in columns.R for a new study):
#   n            positive whole number, the size of each arm (stored as integer)
#   effect       finite number, the true location shift of the treatment arm (0 = null)
#   distribution "normal" or "lognormal"
#
# Invariants:
#   - scenario_id is integer, unique and follows the row position at build time. Adding a grid at
#     the end with bind_grids() keeps earlier ids; adding a value inside an existing grid
#     renumbers the scenarios (and so changes their RNG streams).
#   - Row order does not matter elsewhere: streams and results follow scenario_id.
# Errors:
#   - Stops on missing or unknown columns, naming them.
#   - Stops on a value of the wrong type, naming the column and the expected type.
#   - Stops on a renamed value, naming the value to use instead.
#   - validate_grid() stops on a grid with no rows.
#   - bind_grids() stops when the grids have different columns, or when a grid's scenario_ids are
#     not 1..k (a subset of a grid); subset the bound grid instead; or when called without grids.
# Never:
#   - Reads or writes files.
# Tests: tests/testthat/test-scenarios.R
# ---------------------------------------------------------------------------------------------
# nolint end

#' @export
box::use(./grid[build_grid, bind_grids])

#' @export
box::use(./validate[validate_grid])
