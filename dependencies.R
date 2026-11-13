# Packages for renv's dependency scan to pin. Never executed. This first block lists the tooling
# packages: some are used only from the command line (styler) or from folders listed in
# .renvignore (here and quarto, in reports/). The ones the tests also call are listed too, so
# they stay pinned if a test stops using them.
if (FALSE) {
  library(testthat)
  library(withr)
  library(lintr)
  library(styler)
  library(here)
  library(quarto)
}

# Base packages of the modules that are not built yet (TEMPLATE_DESIGN.md Section 11). Remove a
# line when the module that uses the package is built and renv's scan can see it there.
if (FALSE) {
  library(box) # every module
  library(digest) # store: key hashing
  library(DBI) # store: the SQLite index
  library(RSQLite) # store: the SQLite index
  library(ggplot2) # report: plots
}
