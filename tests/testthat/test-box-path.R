test_that("box.path is the repo root and renv is active", {
  expect_identical(getOption("box.path"), repo_root)
  expect_identical(normalizePath(Sys.getenv("RENV_PROJECT"), winslash = "/"), repo_root)
})

test_that("a module loads from a test through box.path", {
  box::use(tests/testthat/fixtures/box_probe)
  expect_identical(box_probe$probe(), "box_probe loaded")
})

test_that("a module loads from an experiment script through box.path, with renv active", {
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(
    c(
      "box::use(tests/testthat/fixtures/box_probe)",
      "cat(box_probe$probe(), normalizePath(Sys.getenv('RENV_PROJECT'), winslash = '/'), sep = '\\n')"
    ),
    script
  )
  # Run like `Rscript experiments/<name>.R`: from the repo root, with the .Rprofile. Only stdout is
  # compared, so renv startup messages on stderr don't matter.
  output <- withr::with_dir(
    repo_root,
    system2(file.path(R.home("bin"), "Rscript"), shQuote(script), stdout = TRUE, stderr = FALSE)
  )
  expect_identical(output, c("box_probe loaded", repo_root))
})
