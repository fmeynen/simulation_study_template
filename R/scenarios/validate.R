# Checks of a scenario grid against the columns in columns.R.

box::use(./columns[grid_columns, renamed])

quote_names <- function(x) {
  paste0("'", x, "'", collapse = ", ")
}

check_columns <- function(grid) {
  expected <- c("scenario_id", names(grid_columns))
  # Unknown columns first: a typo (efect) then reads as a typo, not as a missing column.
  unknown <- setdiff(names(grid), expected)
  if (length(unknown) > 0L) {
    stop(
      "Unknown column(s) in the scenario grid: ", quote_names(unknown),
      ". Known columns: ", quote_names(expected), ".",
      call. = FALSE
    )
  }
  missing <- setdiff(expected, names(grid))
  if (length(missing) > 0L) {
    stop("Missing column(s) in the scenario grid: ", quote_names(missing), ".", call. = FALSE)
  }
}

check_scenario_id <- function(id) {
  if (!is.integer(id) || anyNA(id) || anyDuplicated(id) > 0L) {
    stop("Column 'scenario_id' must hold unique integers; build grids with build_grid() and bind_grids().",
      call. = FALSE
    )
  }
}

check_values <- function(name, x) {
  column <- grid_columns[[name]]
  if (!is.null(column$values)) {
    old <- intersect(unique(x), names(renamed[[name]]))
    if (length(old) > 0L) {
      stop(
        "Column '", name, "': value ", quote_names(old[1L]), " was renamed to ",
        quote_names(renamed[[name]][[old[1L]]]), ".",
        call. = FALSE
      )
    }
    bad <- setdiff(unique(x), column$values)
    if (!is.character(x) || length(bad) > 0L) {
      stop(
        "Column '", name, "': unknown value(s) ", quote_names(bad),
        "; allowed: ", quote_names(column$values), ".",
        call. = FALSE
      )
    }
  } else if (!column$check(x)) {
    stop("Column '", name, "' must be a ", column$type, ".", call. = FALSE)
  }
}

validate_grid <- function(grid) {
  if (!is.data.frame(grid)) {
    stop("The scenario grid must be a data frame; build it with build_grid().", call. = FALSE)
  }
  if (nrow(grid) == 0L) {
    stop("The scenario grid must have at least one row.", call. = FALSE)
  }
  check_columns(grid)
  check_scenario_id(grid$scenario_id)
  for (name in names(grid_columns)) {
    check_values(name, grid[[name]])
  }
  invisible(grid)
}
