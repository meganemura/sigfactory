#!/bin/bash
# groups.sh FORMS OUTDIR  < patterns, one a line; three at a time
F=$1; O=$2; mkdir -p $O
nl -ba -w1 -s$'\t' | xargs -P3 -d'\n' -I{} bash -c 'n=$(cut -f1 <<<"$1"); p=$(cut -f2 <<<"$1"); ruby '"$(dirname $0)"'/run.rb '$F' /tmp/sf/g$$ "$p" > '$O'/$n.txt 2>&1' _ {}
