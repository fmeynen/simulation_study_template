# 0001: `object_usage_linter` is off

Date: 2026-11-13. Status: accepted.

## Context

TEMPLATE_DESIGN.md Section 11 asked whether `object_usage_linter` works with box modules. It was
tested with lintr 3.4.0 and box 1.2.3 on a module that uses three import forms:

| Import | Use | Result |
|---|---|---|
| `box::use(stats[median, sd])` | `median(x)` | No finding (correct) |
| `box::use(R/helpers)` | `helpers$twice(m)` | "no visible binding for global variable 'helpers'" (false positive) |
| `box::use(./internal[inner_fn])` | `inner_fn(s)` | "no visible global function definition for 'inner_fn'" (false positive) |

The linter also found the real problems in that module: an unused local variable and a call to an
undefined function. But every module uses `R/<module>` imports, so every module would have false
positives. The lint test fails on any finding, so the linter cannot stay on. No other default
linter reported anything for box syntax (such as `R/helpers` inside `box::use()`).

## Decision

`.lintr` switches `object_usage_linter` off (`object_usage_linter = NULL`).

## Consequences

- Unused local variables and calls to undefined functions are not caught by lint. Tests have to
  catch them.
- The `box.linters` package (CRAN) has box-aware replacements. It is not evaluated or installed
  yet; see BACKLOG.md.
