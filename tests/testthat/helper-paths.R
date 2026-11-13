# The repo root, found from the test folder (tests/testthat/), not from options or the working
# directory, so tests can check that box.path and renv point at it.
repo_root <- normalizePath(test_path("..", ".."), winslash = "/")
