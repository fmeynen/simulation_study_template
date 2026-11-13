test_that("code, experiments and tests have no lint", {
  lints <- do.call(c, lapply(c("R", "experiments", "tests"), function(dir) {
    lintr::lint_dir(file.path(repo_root, dir))
  }))
  findings <- vapply(lints, format, character(1L))
  expect(length(lints) == 0L, paste(c("lintr findings:", findings), collapse = "\n"))
})
