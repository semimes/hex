Romanian typed without diacritics gets the right form of a word more often, and English words stop taking Romanian marks they should not. This is a draft: **nothing here has been compiled with Xcode or run on iOS yet**, because no Mac was available. The numbers below come from an offline port of the chooser.

## What changes for someone typing

- **"școala" or "școală", "asculta" or "ascultă".** Most of the words still spelled wrong on `dev` end in "a" where "ă" was meant, or the reverse. Words with such a pair of forms now share what the words around them say: "o" before takes "ă" and "mea" after takes "a" for all of them, so "o seringa" becomes "o seringă" even though the list has no count for that pair of words.
- **A sentence's start and end count as context.** "Școala este" at the start of a sentence, "la școală." at its end. A full stop, "!", "?" and return end a sentence.
- **A richer list.** `ro.diacritics` is rebuilt from the Romanian Wikipedia, Wikisource (new) and Tatoeba, leaving out pages in the pre-1993 spelling or written without diacritics. It is 2.9 MB (0.98 MB gzipped), against 2.7 MB.
- **English stays English.** With English keys and Romanian beside them, a word English rarely uses took Romanian's marks when Romanian writes it with marks 95% of the time. That turned "rational", "exceptional", "polite" and "strain" into Romanian at the start of an English sentence, and the new list would have added "tie" and "spite". The rule now also asks that Romanian uses its marked word at least as often as English uses the plain one, by the two typing models. "si", "maine", "cat", "tara" and "putin" still get their marks.

## Measured offline

The chooser alone, each word typed without diacritics, the Swift code built on Linux and checked case by case against the Python port that produced the counts (no difference on 34,941 cases).

| Sentences | `dev` | This PR |
|---|---|---|
| Typing gate's held-out Romanian set, 11,696 words: wrong | 258 (2.21%) | **185 (1.58%)** |
| Same set: plain words wrongly given a mark | 92 | 58 |
| 4,000 development sentences with punctuation, 23,245 words: wrong | 541 (2.33%) | **376 (1.62%)** |
| English model words the 95% rule can mark, as a share of English words written | 0.069% | 0.024% |

The held-out set has no final punctuation, so its number does not include the sentence-end context. The list leaves out the held-out set and every development sentence. I tuned on the development sentences only.

On the development sentences the same list gets 442 wrong without the sentence's start and end, 410 with the start, and 376 with both. The shared forms can't be switched off alone for a fair count, because the shipped list leaves out a word's own contexts where the forms already say the same.

## Behaviour you may notice

- At a sentence's start "fata mea" now stays as typed. On `dev` it became "fața mea". "Fata" starts more sentences than "Fața", and "fata asta" no longer becomes "față asta". `testRomanianStripOffersTheOtherSpelling` moves to "fata de", which the next word still respells to "față de".
- With two languages on, a one-word sentence ("Cat.") still waits, as on `dev`.
- Eleven English words can newly take marks with no context, all near-ties where Romanian is at least as common: "ti", "tin", "cant", "tau" and seven rarer ones.

## Not verified yet

- Xcode build, the iOS unit suite (two existing tests changed, one new test file) and `ios/scripts/typing-gate.py … ro`, including "English beside Romanian: correct words changed".
- The gate numbers in `ios/docs/keyboard.md` are still those measured before this change.
- A demo recording. I will add all three once a Mac is available.

On Linux: the Romanian extension type-checks against stubs of the app's types, and `RomanianDiacriticsTests` plus the existing chooser test pass (3 tests).

## Overlap with open drafts

#63 rewrites `RomanianDiacritics.scores` to read lines as bytes, and #64 wraps two return values in the same file. Both will conflict with this textually; whichever lands second needs a small rebase, which I can do.

## Credits

Romanian Wikisource (CC BY-SA 4.0) is added to `ios/docs/acknowledgements.md` and Settings › Acknowledgements beside Wikipedia and Tatoeba. Only word counts are kept, not text. Leipzig Corpora was still unreachable, and no subtitle or Google data is used.
