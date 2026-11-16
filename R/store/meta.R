# What every stored file and run records about where it came from: creation time and git commit.

box::use(./paths[repo_root])

# The commit is looked up at most once a minute: cached() calls this for every stored file, and
# starting git costs tens of milliseconds on Windows.
commit_memo <- new.env()

read_git_commit <- function() {
  commit <- tryCatch(
    suppressWarnings(system2("git", c("-C", shQuote(repo_root), "rev-parse", "HEAD"), stdout = TRUE, stderr = FALSE)),
    error = function(e) NA_character_
  )
  if (length(commit) != 1L || !is.null(attr(commit, "status")) || !grepl("^[0-9a-f]{40}$", commit)) {
    return(NA_character_)
  }
  commit
}

git_commit <- function() {
  now <- Sys.time()
  if (is.null(commit_memo$at) || difftime(now, commit_memo$at, units = "secs") > 60) {
    commit_memo$value <- read_git_commit()
    commit_memo$at <- now
  }
  commit_memo$value
}

# ISO 8601 with the offset written as +hh:mm.
now_iso <- function() {
  sub("([+-][0-9]{2})([0-9]{2})$", "\\1:\\2", format(Sys.time(), "%Y-%m-%dT%H:%M:%S%z"))
}
