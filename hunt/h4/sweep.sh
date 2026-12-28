#!/bin/bash
# one gem: copy, run rbs, keep crash lines
g=$1; w=/tmp/sweep/$g; mkdir -p /tmp/sweep /tmp/sweeplog; rm -rf "/tmp/sweep/$g"; cp -r /tmp/gemsrc/$g $w
[ $g = steep-2.2.0 ] && rm -f $w/Steepfile $w/Gemfile*; mkdir -p $w/config; echo 'Sigfactory.infer_types = true' > $w/config/sigfactory.rb
( timeout 900 /tmp/run.sh $w init; timeout 900 /tmp/run.sh $w rbs ) > /tmp/sweeplog/$g 2>&1; echo "exit $?" >> /tmp/sweeplog/$g
