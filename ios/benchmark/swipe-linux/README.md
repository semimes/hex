# Swipe benchmark on Linux

Scores Hex's swipe decoder on English, Romanian and mixed text without a Mac. It compiles the
keyboard's own decoder sources (`HEXShared/FullKeyboard/SwipeDecoder*.swift`,
`TypingDecoder*.swift`, `SwipeReadings.swift`, and `RomanianDiacritics`) with Swift for Linux
and reads the bundled models (`HEXKeyboard/TypingModel`). It measures the decoder and the
bilingual mix. It does not run the key plane, the engine or UIKit, so spacing, capitals, the
strip and taps that slide are not covered: `SwipeBenchmarkTests` and `TypingReplayTests` on
a simulator cover those.

Needs Swift 6.2 for Linux (https://www.swift.org/install/linux/) and Python 3. Nothing is
downloaded and nothing is written into the repository.

```sh
export OUT=/tmp/hex-swipe-linux                    # build output and sets, about 400 MB
ios/benchmark/swipe-linux/build.sh                 # $OUT/swipe-eval
python3 ios/benchmark/swipe-linux/sets.py --out $OUT/sets
mkdir -p $OUT/read
for set in $OUT/sets/*.tsv; do
  $OUT/swipe-eval "$set" > "$OUT/read/$(basename "$set" .tsv).jsonl"
done
python3 ios/benchmark/swipe-linux/score.py $OUT/read --from 600
```

`sets.py` swipes the typing gate's held-out Tatoeba sentences
(`android/benchmark/typing/held-out/{en,ro}.tsv.gz`) with the finger model both keyboards are
scored with (`android/benchmark/typing/swipe_paths.py`, typical fingers, 120 Hz), on one QWERTY
grid. Every word is swiped with the true words before it as context. The sets are the sentences
as they are (`en`, `ro`), two sentences with a full stop between them (`en.en`, `ro.ro`,
`en.ro`, `ro.en`), two run together as one line (`en>ro`, `ro>en`), and a sentence with one
word of the other language put in (`en+ro`, `ro+en`). Sentences 0 to 599 are for trying changes
on, 600 to 1199 for reporting.

`swipe-eval` reads each swipe with English's decoder and Romanian's, as Bilingual swipe does on
English's keys with Romanian beside them, and writes the first four readings each way.
`score.py` counts how often the word meant came first, and how often it was typed or in the
strip (among the first four).

One part is a stand-in. The second language's share follows the words before
(`AutocorrectEngine.languageLean`), which asks the iPhone's dictionary which language knows a
word; here the typing models and `en.valid` answer. The figures for mixed text depend on it.

## Running the decoder's tests

`build.sh test` compiles one of `HEXMobileTests`' files against the same sources and runs the
tests named, for a test that needs only the decoder:

```sh
ios/benchmark/swipe-linux/build.sh test SwipeReadingsTests.swift SwipeReadingsTests \
  testBothLanguagesCostsAreWeighedAlike testRomanianSpellingsShareTheirOdds
```

`KeyboardLayout` here is a stand-in with ten keys a row (`Stubs.swift`), so a test that depends
on the keyboard's exact metrics can differ from the simulator.

## Results (2026-12-25)

Sentences 600 to 1199, 60,857 swipes, typical fingers. "Before" is `origin/dev` at 400d553e;
"after" adds one language weight for both languages' readings and Romanian's spellings
(`SwipeReadings`). "Alone" is the word's own language's decoder with no second language, which
the mix can't be expected to beat.

First word right:

| Set | Language | Swipes | Before | After | Alone |
|---|---|---:|---:|---:|---:|
| Every set | English | 31,674 | 93.1% | 94.2% | 94.2% |
| Every set | Romanian | 29,183 | 83.3% | 91.9% | 93.1% |
| `en` | English | 3,874 | 93.7% | 95.1% | 95.2% |
| `ro` | Romanian | 3,557 | 84.2% | 92.6% | 93.7% |
| `en>ro` | English | 3,874 | 92.9% | 93.9% | 93.9% |
| `en>ro` | Romanian | 3,584 | 82.1% | 90.3% | 92.6% |
| `ro>en` | English | 3,932 | 92.1% | 93.7% | 93.8% |
| `ro>en` | Romanian | 3,557 | 83.5% | 92.6% | 93.5% |
| `en+ro` | Romanian, the one word | 600 | 83.0% | 86.0% | 88.7% |
| `ro+en` | English, the one word | 600 | 90.3% | 89.8% | 92.5% |

Typed or in the strip went from 97.6% to 97.8% in English and from 98.3% to 98.6% in Romanian.
3,509 words that came out wrong now come out right, and 627 the other way.

What is left:

- 3.5% of Romanian words still go in as another spelling of the same keys ("aceasta" for
  "această", "viață" for "viața"): both are words, and the word before doesn't say which.
- One word of the other language inside a sentence is the weakest case, and the English one
  got no better (89.8% against 90.3%, 3 words of 600): the words before say the other language.
- The first word after a full stop is right 85.4% of the time in English and 86.2% in Romanian.
  The share starts again at 0.4 there, and the decoder has no word before to go on.
