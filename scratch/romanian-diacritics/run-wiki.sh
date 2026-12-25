#!/bin/bash
# Wikipedia's contexts in 4 shards of its pages (every context kept; the merge applies the minimum).
cd /tmp/rosim
for k in 0 1 2 3; do
  [ -s counts/wiki-$k.pkl ] || SHARD=$k/4 python3 rocount2.py counts/plan2.pkl counts/wiki-$k.pkl /home/user/workspace/repo/.local-corpus/ro/rowiki-latest-pages-articles.xml.bz2 2> counts/wiki-$k.log &
done
wait
sleep infinity
