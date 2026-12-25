#!/bin/bash
# The full list from Wikipedia, Wikisource and Tatoeba (held-out, dev, dev2 and hyphen sentences left out). Resumable.
cd /home/user/workspace/repo/ios
C=/home/user/workspace/repo/.local-corpus/ro
X="--exclude ../android/benchmark/typing/held-out/ro.tsv.gz /tmp/rosim/set2/ro-dev.jsonl /tmp/rosim/set2/ro-dev2.txt /tmp/rosim/set2/ro-hyphen.txt"
[ -s $C/ro2.full ] || { python3 scripts/build-romanian-diacritics.py $C/ro2.full.part $C/rowiki.txt.gz $C/rowikisource.txt.gz $C/ron_sentences_detailed.tsv.bz2 $X 2> /tmp/rosim/build-c.log && mv $C/ro2.full.part $C/ro2.full; }
sleep infinity
