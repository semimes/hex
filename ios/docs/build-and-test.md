# Build and test

Part of [Hex for iPhone](../README.md).

Prerequisites: Xcode 26+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.46.0+.

```sh
cd ios
xcodegen generate
xcodebuild test -project HEXMobile.xcodeproj -scheme HEXMobile -destination "id=<SIM_UDID>"
```

The emoji index files are generated and committed: after changing
`scripts/emoji-aliases-en.txt` or the sources, run `scripts/build-emoji-data.py`
(it downloads the pinned Unicode and CLDR files, or reads them from `--sources`).

The cleanup tagger's schema-3 Core ML package (`CleanupTaggerV3.mlpackage`, ~28.5 MB)
is downloaded on demand by the host app (`CleanupV3ModelStore`, release
`model-cleanup-tagger-3`) into `Application Support/models/cleanup-v3/`; neither
`HEX.app` nor `HEXKeyboard.appex` bundles its weights.

Labs › Smart context autocorrect's typing model (`HexTypingLM.mlpackage`) is downloaded
on demand by the host app too (`TypingLMModelStore`, release `ios-typing-lm-v1`), compiled
there, and kept in the App Group's `Application Support/models/typing-lm-v1/` for the
keyboard to load; neither target bundles its weights. The simulator and the tests have no
download: `HEX_TYPING_LM_DIR` (a debug build only) names a folder to load from instead,
holding a compiled `HexTypingLM.mlmodelc`, the release's `tokenizer.json` and
`metadata.json`. With it set (`TEST_RUNNER_HEX_TYPING_LM_DIR` for xcodebuild), the opt-in
tests run against the real model: `CleanupV3Tests` checks the tokenizer against the
trainer's on every case of the exporter's `tokenizer-parity.json`,
`KeyboardRuntimeFixesTests` the model's answers against its `reference.json`, and
`RetroactiveRepairTests` the repair corpus with the model answering. `HEX_TYPING_LM_ZIP`
names the release's own zip (`HexTypingLM-38M-v1-fp16.zip`): `CleanupV3Tests` then puts it
through the installer as a download would be (its size and digest must be the pinned ones),
compiles it, loads it and asks it a word boundary and a clause. `scripts/typing-gate.py`'s
replay types with the switch on when `TEST_RUNNER_HEX_TYPING_GATE_SMART_CONTEXT=1` is set
beside `HEX_TYPING_LM_DIR`.

For private English–Romanian builds, the keyboard extension also recognizes two
optional local resources. Convert the verified English `en-840` dictionary with
Jex's `convert-gboard-lm.py` to obtain `jex-lm.bin`. From the checkout root,
convert the verified language-ID model with
`python3 ios/scripts/convert-gboard-langid.py tflite_langid.tflite gboard-langid.bin`.
Copy these files to the root of the built
`HEXKeyboard.appex` before packaging and signing; do not add the weights or
source packs to Git. Without them the keyboard uses its regular typing models.
The private resources run only for eligible autocorrect fields, entirely on device.
The English model ranks tap candidates and predicts next words; the classifier
adds a bounded preference when the two tap models disagree.
The string projection is adapted from TensorFlow Models' `seq_flow_lite`
([Apache 2.0](LICENSE-TensorFlow-Models.txt)).

### Romanian diacritics list

`HEXKeyboard/TypingModel/ro.diacritics` is counted from the Romanian Wikipedia's and Wikisource's
pages and Tatoeba's Romanian sentences, leaving out the typing gate's held-out set and the
development sentences the choice was tuned on (`android/benchmark/typing/romanian_set.py` writes
them: `ro-dev.jsonl`, `ro-dev2.txt` and `ro-hyphen.txt`). Keep the downloads in `.local-corpus/`
(ignored). `--text` writes a dump's text once, without the pages in an older spelling or without
diacritics; counting then takes about 10 minutes and 1 GB of memory:

```sh
cd ../.local-corpus/ro
python3 ../../ios/scripts/build-romanian-diacritics.py rowiki.txt.gz --text rowiki-latest-pages-articles.xml.bz2
python3 ../../ios/scripts/build-romanian-diacritics.py rowikisource.txt.gz --text rowikisource-latest-pages-articles.xml.bz2
cd ../../ios
python3 scripts/build-romanian-diacritics.py ../.local-corpus/ro/ro.full \
  ../.local-corpus/ro/rowiki.txt.gz ../.local-corpus/ro/rowikisource.txt.gz ../.local-corpus/ro/ron_sentences_detailed.tsv.bz2 \
  --exclude ../android/benchmark/typing/held-out/ro.tsv.gz ro-dev.jsonl ro-dev2.txt ro-hyphen.txt
python3 scripts/build-romanian-diacritics.py HEXKeyboard/TypingModel/ro.diacritics --prune ../.local-corpus/ro/ro.full
```

`--prune` ships one line per word with its contexts, keeping those seen at least 6 times that move
its odds from what the word's own share and its form's contexts already say, and the forms' contexts
("-a<o", "-a>mea") seen at least 20 times that move theirs: 2.9 MB (0.98 MB gzipped), against
18 MB as one line per context with every context seen 3 times.

The dumps are https://dumps.wikimedia.org/rowiki/latest/rowiki-latest-pages-articles.xml.bz2 and
https://dumps.wikimedia.org/rowikisource/latest/rowikisource-latest-pages-articles.xml.bz2; the
Tatoeba export is https://downloads.tatoeba.org/exports/per_language/ron/ron_sentences_detailed.tsv.bz2.

### Replaying real typing

`TypingReplayTests` runs converted swipe or tap recordings through the live key plane,
Swipe typing or Spatial autocorrect, and spacing. Prefix runner variables with
`TEST_RUNNER_` (`HEX_SWIPE_REPLAY`, `HEX_TAP_REPLAY`, optional `HEX_REPLAY_LIMIT` and
`HEX_REPLAY_OUT`):

```sh
TEST_RUNNER_HEX_SWIPE_REPLAY=/path/swipes.json xcodebuild test \
  -project HEXMobile.xcodeproj -scheme HEXMobile -destination "id=<SIM_UDID>" \
  -only-testing:HEXMobileTests/TypingReplayTests
```

See [`benchmark/typing-replay/README.md`](../benchmark/typing-replay/README.md) for the
JSON schemas, scoring metrics, public datasets, and `convert.py` commands.
