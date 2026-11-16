# Clean-up: list_files() shows the stored files and the runs that use them; prune() deletes those
# no kept run refers to. A run refers to stored files through its manifest's units table.

box::use(
  ./index[all_files, delete_files],
  ./paths[check_run_key, results_root, stored_path, summary_path],
  ./write[check_writable],
)

# Every run folder with a manifest -> data frame(experiment, run_key, smoke, created_at, label),
# and, as attribute "manifests", the manifests by label (<experiment>/<run key>).
list_runs <- function() {
  paths <- Sys.glob(file.path(results_root(), "runs", "*", "*", "manifest.rds"))
  manifests <- lapply(paths, readRDS)
  runs <- data.frame(
    experiment = basename(dirname(dirname(paths))),
    run_key = basename(dirname(paths)),
    smoke = vapply(manifests, function(m) isTRUE(m$smoke), logical(1L)),
    created_at = vapply(manifests, function(m) as.character(m$created_at), character(1L)),
    stringsAsFactors = FALSE
  )
  runs$label <- file.path(runs$experiment, runs$run_key) # character(0) for no runs, unlike paste0()
  names(manifests) <- runs$label
  attr(runs, "manifests") <- manifests
  runs
}

# Whether each index row is referred to by the manifest: result units by unit_path, generated
# data by its key (the scenario key).
refers_to <- function(manifest, index) {
  units <- manifest$units
  unit_paths <- if (is.null(units$unit_path)) character() else units$unit_path
  scenario_keys <- if (is.null(units$scenario_key)) character() else units$scenario_key
  (index$kind == "unit" & index$path %in% unit_paths) | (index$kind == "generated" & index$key %in% scenario_keys)
}

# The files table: one row per index row, with its size and the runs using it.
files_table <- function(index, runs) {
  manifests <- attr(runs, "manifests")
  used <- vapply(manifests, refers_to, logical(nrow(index)), index = index)
  used <- matrix(used, nrow = nrow(index))
  labels <- runs$label
  sizes <- vapply(seq_len(nrow(index)), function(i) {
    file.size(stored_path(index$kind[[i]], index$path[[i]]))
  }, numeric(1L))
  data.frame(
    path = index$path,
    kind = index$kind,
    source = index$source,
    source_version = as.integer(index$source_version),
    size_bytes = sizes,
    created_at = index$created_at,
    n_runs = as.integer(rowSums(used)),
    runs = vapply(seq_len(nrow(index)), function(i) {
      paste(sort(labels[used[i, ]]), collapse = ", ")
    }, character(1L)),
    stringsAsFactors = FALSE
  )
}

list_files <- function() {
  files_table(all_files(), list_runs())
}

# created_at (ISO 8601 with a +hh:mm offset) as seconds since the epoch; -Inf when unreadable.
created_seconds <- function(created_at) {
  seconds <- as.numeric(as.POSIXct(
    sub("([+-][0-9]{2}):([0-9]{2})$", "\\1\\2", created_at),
    format = "%Y-%m-%dT%H:%M:%S%z", tz = "UTC"
  ))
  seconds[is.na(seconds)] <- -Inf
  seconds
}

# The latest run per experiment (all runs tied at the latest time) and every run with a full
# summary.
default_keep <- function() {
  runs <- list_runs()
  seconds <- created_seconds(runs$created_at)
  latest <- seconds == stats::ave(seconds, runs$experiment, FUN = max)
  full_summary <- file.exists(summary_path(runs$experiment, runs$run_key, FALSE, "csv"))
  sort(unique(runs$run_key[latest | full_summary]))
}

stored_path_of <- function(files) {
  vapply(seq_len(nrow(files)), function(i) stored_path(files$kind[[i]], files$path[[i]]), character(1L))
}

format_bytes <- function(bytes) {
  format(structure(bytes, class = "object_size"), units = "auto", standard = "SI")
}

check_keep <- function(keep, runs) {
  if (!is.character(keep)) {
    stop("'keep' must be a character vector of run keys (16 hex characters).", call. = FALSE)
  }
  for (key in keep) check_run_key(key)
  unknown <- setdiff(keep, runs$run_key)
  if (length(unknown) > 0L) {
    stop(
      "No run folder for run key(s) in 'keep': ", paste0("'", unknown, "'", collapse = ", "),
      ". Nothing was deleted; see store$default_keep() for the runs there are.",
      call. = FALSE
    )
  }
  invisible(keep)
}

prune <- function(keep = default_keep(), dry_run = TRUE) {
  if (!(isTRUE(dry_run) || isFALSE(dry_run))) {
    stop("'dry_run' must be TRUE or FALSE; got ", paste(deparse(dry_run), collapse = " "), ".", call. = FALSE)
  }
  if (!dry_run) check_writable()
  runs <- list_runs()
  check_keep(keep, runs)
  index <- all_files()
  kept <- runs[runs$run_key %in% keep, ]
  attr(kept, "manifests") <- attr(runs, "manifests")[kept$label]
  files <- files_table(index, runs)
  files <- files[files_table(index, kept)$n_runs == 0L, ]
  rownames(files) <- NULL
  total <- sum(files$size_bytes, na.rm = TRUE)
  if (!dry_run) {
    # Index rows first: a crash before the file is deleted leaves a file without a row, which
    # cached() never reuses.
    delete_files(files$path)
    unlink(stored_path_of(files))
  }
  message(
    "store: prune ", if (dry_run) "would delete " else "deleted ", nrow(files), " stored file(s), ",
    format_bytes(total), "; keeping ", nrow(kept), " run(s)."
  )
  list(files = files, total_bytes = total, dry_run = dry_run)
}
