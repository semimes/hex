#!/bin/bash
# Resumable: each count is skipped once its pickle is there. Sleeps at the end so the supervisor does not rerun it.
cd /tmp/rosim
job() { out=$1; shift; [ -s counts/$out.pkl ] || python3 rocount.py ctx counts/plan.pkl counts/$out.pkl "$@" 2> counts/$out.log; }
job wiki --min 3 /home/user/workspace/repo/.local-corpus/ro/rowiki-latest-pages-articles.xml.bz2 &
job wikisource --no-edges /home/user/workspace/repo/.local-corpus/ro/rowikisource-latest-pages-articles.xml.bz2 &
job europarl raw/europarl.ro.txt.gz &
wait
echo ALLDONE > counts/done
sleep infinity
