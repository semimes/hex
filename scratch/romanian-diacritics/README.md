# Scratch: Romanian diacritics experiments (backup, not for `dev`)

Working files of https://ampcode.com/threads/T-01a2aa8b-ff91-72ae-99e0-d1751d63c483, pushed so a lost
devbox loses nothing. The pull request is built on `romanian-word-forms`; this branch is never merged.

- `rocount.py`, `rocount2.py`: per-source counts (spellings, contexts, the final a/ă class) from
  Romanian Wikipedia, Wikisource, Europarl and Tatoeba, as pickles under `/tmp/rosim/counts`.
- `sim2.py`: a model merged from those counts with per-source weights, scored on sentences typed
  without diacritics. `sim.py`: a port of the shipped chooser, reading `ro.diacritics` itself.
- Development sentences: Tatoeba's shuffle (seed 40) rows 0-299 (`ro-dev.jsonl`) and 2300-6299
  (`dev2.txt`), neither in the held-out 2,000.
