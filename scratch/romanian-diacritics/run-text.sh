#!/bin/bash
# Article text of the two dumps, once (the builder's --text).
cd /home/user/workspace/repo/ios
[ -s /home/user/workspace/repo/.local-corpus/ro/rowiki.txt.gz ] || { python3 scripts/build-romanian-diacritics.py /home/user/workspace/repo/.local-corpus/ro/rowiki.txt.gz.part --text /home/user/workspace/repo/.local-corpus/ro/rowiki-latest-pages-articles.xml.bz2 2> /tmp/rosim/text-wiki.log && mv /home/user/workspace/repo/.local-corpus/ro/rowiki.txt.gz.part /home/user/workspace/repo/.local-corpus/ro/rowiki.txt.gz; } &
[ -s /home/user/workspace/repo/.local-corpus/ro/rowikisource.txt.gz ] || { python3 scripts/build-romanian-diacritics.py /home/user/workspace/repo/.local-corpus/ro/rowikisource.txt.gz.part --text /home/user/workspace/repo/.local-corpus/ro/rowikisource-latest-pages-articles.xml.bz2 2> /tmp/rosim/text-wikisource.log && mv /home/user/workspace/repo/.local-corpus/ro/rowikisource.txt.gz.part /home/user/workspace/repo/.local-corpus/ro/rowikisource.txt.gz; } &
wait
sleep infinity
