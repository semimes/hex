#!/bin/bash
cd /tmp/rosim
[ -s counts/wiki.pkl ] || python3 rocount2.py counts/plan2.pkl counts/wiki.pkl --min 3 /home/user/workspace/repo/.local-corpus/ro/rowiki-latest-pages-articles.xml.bz2 2> counts/wiki.log
sleep infinity
