# The grid columns of the study and the values that were renamed. A new study changes this file
# (and the "Grid columns" list in the header of __init__.R).

is_positive_whole <- function(x) {
  is.numeric(x) && all(is.finite(x) & x >= 1 & x == round(x))
}

is_finite_number <- function(x) {
  is.numeric(x) && all(is.finite(x))
}

# Whole numbers become integers; anything else is left for the check to reject.
as_integer_if_whole <- function(x) {
  if (is.numeric(x) && all(is.finite(x) & x == round(x))) as.integer(x) else x
}

# Each column has a check and a description of the expected type, or a set of allowed values;
# build_grid() applies `coerce`, when given, before the checks.
grid_columns <- list(
  n = list(check = is_positive_whole, type = "positive whole number", coerce = as_integer_if_whole),
  effect = list(check = is_finite_number, type = "finite number"),
  distribution = list(values = c("normal", "lognormal"))
)

# Old value -> new value, per column, so settings written before a rename fail with a hint.
renamed <- list(
  distribution = c(gaussian = "normal")
)
