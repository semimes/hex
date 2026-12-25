#!/bin/bash
# Snapshot the worktree's changes and the scratch scripts onto romanian-word-forms-wip (never merged)
# without touching the worktree or its index, and push it.
set -e
R=/home/user/workspace/repo
cd $R
export GIT_INDEX_FILE=/tmp/rosim/backup.index
rm -f $GIT_INDEX_FILE
git read-tree HEAD
git add -A -- ios android 2>/dev/null
mkdir -p /tmp/rosim/snap/scratch/romanian-diacritics
cp /tmp/rosim/*.py /tmp/rosim/*.sh /tmp/rosim/pr-body.md /tmp/rosim/swiftcheck/make.sh /tmp/rosim/swiftcheck/main.swift /tmp/rosim/swiftcheck/stubs.swift /tmp/rosim/swiftcheck/typecheck.sh /tmp/rosim/swiftcheck/xctest.sh /tmp/rosim/snap/scratch/romanian-diacritics/ 2>/dev/null || true
cp /tmp/rosim/*.log /tmp/rosim/snap/scratch/romanian-diacritics/ 2>/dev/null || true
git show romanian-word-forms-wip:scratch/romanian-diacritics/README.md > /tmp/rosim/snap/scratch/romanian-diacritics/README.md
for f in /tmp/rosim/snap/scratch/romanian-diacritics/*; do
  blob=$(git hash-object -w "$f")
  git update-index --add --cacheinfo 100644,$blob,scratch/romanian-diacritics/$(basename "$f")
done
tree=$(git write-tree)
parent=$(git rev-parse romanian-word-forms-wip)
if [ "$tree" = "$(git rev-parse $parent^{tree})" ]; then echo "nothing new"; exit 0; fi
commit=$(git commit-tree $tree -p $parent -m "Scratch backup: ${1:-work in progress}

Never merged.

Amp-Thread-ID: https://ampcode.com/threads/T-01a2aa8b-ff91-72ae-99e0-d1751d63c483")
git update-ref refs/heads/romanian-word-forms-wip $commit
unset GIT_INDEX_FILE
git push -q origin romanian-word-forms-wip 2>&1 | tail -1
echo "backed up $commit"
