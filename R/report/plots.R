# Report plots and their shared theme.

box::use(./columns[check_choice, check_metric])

theme_report <- function() {
  ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(
      legend.position = "bottom",
      panel.grid.minor = ggplot2::element_blank(),
      strip.text = ggplot2::element_text(face = "bold")
    )
}

plot_metric <- function(aggregation, metric, x = NULL) {
  columns <- check_metric(aggregation, metric)
  parameters <- columns$parameters
  if (is.null(x)) x <- parameters[1L]
  check_choice(x, parameters, "a scenario parameter of the aggregation table", "Scenario parameters")
  data <- aggregation[!is.na(aggregation[[metric]]), , drop = FALSE]
  if (nrow(data) == 0L) stop("The metric '", metric, "' has no value in the aggregation table.", call. = FALSE)
  data$method <- factor(data$method, levels = unique(aggregation$method)) # legend in order of first appearance
  others <- setdiff(parameters, x)
  facets <- others[vapply(data[others], function(column) length(unique(column)) > 1L, logical(1L))]

  plot <- ggplot2::ggplot(
    data,
    ggplot2::aes(
      x = .data[[x]], y = .data[[metric]], colour = .data$method, shape = .data$method,
      linetype = .data$method, group = .data$method
    )
  ) +
    ggplot2::geom_line() +
    ggplot2::geom_point() +
    ggplot2::scale_colour_brewer(palette = "Dark2") +
    ggplot2::labs(x = x, y = metric, colour = "Method", shape = "Method", linetype = "Method") +
    theme_report()
  if (length(facets) > 0L) {
    plot <- plot + ggplot2::facet_wrap(facets, labeller = ggplot2::label_both)
  }
  plot
}
