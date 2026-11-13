# Glossary

Domain terms used in code, reports and plans. Each term has a definition and an _Avoid_ line with
synonyms not to use. Add a term here when you introduce one.

**Slow test**: a test that runs only with `RUN_SLOW_TESTS=true`, such as a Monte Carlo check; it
starts with `skip_if_not_slow()`.
_Avoid_: long test, heavy test.

<!-- Format:
**Term**: definition.
_Avoid_: synonym, synonym.
-->
