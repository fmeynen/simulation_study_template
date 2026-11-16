# Report plots and their shared theme.

box::use(./columns[check_metric, quote_all, show_name])

theme_report <- function() {
  ggplot2::theme_minimal(base_size = 11) +
    ggplot2::theme(
      legend.position = "bottom",
      panel.grid.minor = ggplot2::element_blank(),
      strip.text = ggplot2::element_text(face = "bold")
    )
}

plot_metric <- function(summary, metric, x = "n") {
  columns <- check_metric(summary, metric)
  parameters <- setdiff(columns$scenario, "scenario_id")
  if (!(is.character(x) && length(x) == 1L && x %in% parameters)) {
    stop(
      show_name(x), " is not a scenario column of the summary. Scenario columns: ", quote_all(parameters), ".",
      call. = FALSE
    )
  }
  data <- summary[!is.na(summary[[metric]]), , drop = FALSE]
  data$method <- factor(data$method, levels = unique(summary$method)) # legend in order of first appearance
  if (nrow(data) == 0L) stop("The metric '", metric, "' has no value in the summary.", call. = FALSE)
  others <- setdiff(parameters, x)
  facets <- others[vapply(data[others], function(column) length(unique(column)) > 1L, logical(1L))]

  plot <- ggplot2::ggplot(
    data,
    ggplot2::aes(x = .data[[x]], y = .data[[metric]], colour = .data$method, group = .data$method)
  ) +
    ggplot2::geom_line() +
    ggplot2::geom_point() +
    ggplot2::scale_colour_brewer(palette = "Dark2") +
    ggplot2::labs(x = x, y = metric, colour = "Method") +
    theme_report()
  if (length(facets) > 0L) {
    plot <- plot + ggplot2::facet_wrap(facets, labeller = ggplot2::label_both)
  }
  plot
}
