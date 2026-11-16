# Building and binding scenario grids. The checks are in validate.R.

box::use(
  ./columns[grid_columns],
  ./validate[validate_grid],
)

build_grid <- function(...) {
  values <- list(...)
  if (length(values) == 0L || is.null(names(values)) || any(names(values) == "")) {
    stop("build_grid() needs named arguments, one per grid column, e.g. build_grid(n = c(10, 20)).", call. = FALSE)
  }
  grid <- expand.grid(values, KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  for (name in intersect(names(grid), names(grid_columns))) {
    coerce <- grid_columns[[name]]$coerce
    if (!is.null(coerce)) grid[[name]] <- coerce(grid[[name]])
  }
  grid <- cbind(scenario_id = seq_len(nrow(grid)), grid)
  validate_grid(grid)
  grid
}

bind_grids <- function(...) {
  grids <- list(...)
  if (length(grids) == 0L) {
    stop("bind_grids() needs at least one grid.", call. = FALSE)
  }
  columns <- names(grids[[1L]])
  for (i in seq_along(grids)) {
    grid <- grids[[i]]
    if (!setequal(names(grid), columns)) {
      stop(
        "bind_grids(): the grids have different columns: ",
        paste(columns, collapse = ", "), " vs ", paste(names(grid), collapse = ", "), ".",
        call. = FALSE
      )
    }
    # Binding numbers the scenarios 1..k, so an input numbered otherwise (a subset of a grid)
    # would get new ids and new RNG streams without notice.
    if (!identical(grid$scenario_id, seq_len(nrow(grid)))) {
      stop(
        "bind_grids(): the scenario_ids of grid ", i, " are not 1..k; bind grids made by build_grid() ",
        "and subset the bound grid afterwards.",
        call. = FALSE
      )
    }
  }
  bound <- do.call(rbind, lapply(grids, function(grid) grid[, columns]))
  bound$scenario_id <- seq_len(nrow(bound))
  rownames(bound) <- NULL
  validate_grid(bound)
  bound
}
