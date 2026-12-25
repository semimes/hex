#!/bin/bash
# Once the article text is there: the full lists with and without Wikisource (held-out, dev and dev2 left out).
cd /home/user/workspace/repo/ios
while [ ! -s /home/user/workspace/repo/.local-corpus/ro/rowiki.txt.gz ]; do sleep 20; done
X="--exclude ../android/benchmark/typing/held-out/ro.tsv.gz /tmp/rosim/set2/ro-dev.jsonl /tmp/rosim/set2/ro-dev2.txt /tmp/rosim/set2/ro-hyphen.txt"
[ -s /home/user/workspace/repo/.local-corpus/ro/ro.full ] || { python3 scripts/build-romanian-diacritics.py /home/user/workspace/repo/.local-corpus/ro/ro.full.part /home/user/workspace/repo/.local-corpus/ro/rowiki.txt.gz /home/user/workspace/repo/.local-corpus/ro/rowikisource.txt.gz /home/user/workspace/repo/.local-corpus/ro/ron_sentences_detailed.tsv.bz2 $X 2> /tmp/rosim/build-b.log && mv /home/user/workspace/repo/.local-corpus/ro/ro.full.part /home/user/workspace/repo/.local-corpus/ro/ro.full; } &
[ -s /home/user/workspace/repo/.local-corpus/ro/ro-wiki.full ] || { python3 scripts/build-romanian-diacritics.py /home/user/workspace/repo/.local-corpus/ro/ro-wiki.full.part /home/user/workspace/repo/.local-corpus/ro/rowiki.txt.gz /home/user/workspace/repo/.local-corpus/ro/ron_sentences_detailed.tsv.bz2 $X 2> /tmp/rosim/build-a.log && mv /home/user/workspace/repo/.local-corpus/ro/ro-wiki.full.part /home/user/workspace/repo/.local-corpus/ro/ro-wiki.full; } &
wait
sleep infinity
