# The PSOCK cluster of a parallel run, map_tasks() and default_n_cores().

box::use(./worker[compute_task])

# The number of physical cores minus one, at least 1; 1 when the number of physical cores is
# unknown.
default_n_cores <- function() {
  physical <- parallel::detectCores(logical = FALSE)
  if (is.na(physical)) {
    return(1L)
  }
  max(1L, as.integer(physical) - 1L)
}

# Starts n_cores workers without the init file (.Rprofile), gives them the main process's library
# paths and box.path, sets the store's write guard, loads the worker module and checks that every
# worker has the guard. Keeps the caller's RNG state (choosing a port may draw a random number).
start_cluster <- function(n_cores) {
  box_path <- getOption("box.path")
  if (is.null(box_path)) {
    stop("Parallel running needs the option box.path (set by .Rprofile) to give it to the workers.",
      call. = FALSE
    )
  }
  cluster <- withr::with_preserve_seed(
    parallel::makePSOCKcluster(n_cores, rscript_args = "--no-init-file")
  )
  ok <- FALSE
  on.exit(if (!ok) parallel::stopCluster(cluster), add = TRUE)
  parallel::clusterCall(
    cluster,
    function(lib_paths, box_path) {
      .libPaths(lib_paths)
      options(box.path = box_path)
      Sys.setenv(SIM_STORE_READ_ONLY = "true")
      invisible(NULL)
    },
    .libPaths(), box_path
  )
  guards <- unlist(parallel::clusterEvalQ(cluster, {
    box::use(R/pipeline/worker)
    Sys.getenv("SIM_STORE_READ_ONLY")
  }))
  if (!all(guards == "true")) stop("A worker started without the store's write guard.", call. = FALSE)
  ok <- TRUE
  cluster
}

# Runs compute_task() on each task: in this process when cluster is NULL, otherwise on the
# cluster with load balancing. The function sent to the workers has the global environment as
# its enclosure (where start_cluster() loaded the worker module), so no module environment is
# serialised.
map_tasks <- function(tasks, cluster) {
  if (is.null(cluster)) {
    return(lapply(tasks, compute_task))
  }
  on_worker <- function(task) worker$compute_task(task)
  environment(on_worker) <- globalenv()
  parallel::parLapplyLB(cluster, tasks, on_worker)
}
