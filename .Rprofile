# Activate the renv project library (created by renv::init()).
if (file.exists("renv/activate.R")) {
  source("renv/activate.R")
}

# Let box::use(R/<module>) work from experiments/, tests/ and reports/.
# R reads this file from the working directory at startup, so getwd() is the repo root here.
options(box.path = normalizePath(getwd(), winslash = "/"))
