#!/bin/bash
# try.sh NAME FILE: puts FILE as the controller in a copy, rbs+check, prints findings
rm -rf /tmp/try_$1; cp -r /tmp/shopk /tmp/try_$1; cd /tmp/try_$1
rm -rf sig/sigfactory/k_* $(find app -name 'k_*.rb' ! -name k_authed.rb) 
[ -n "$3" ] && rm app/controllers/concerns/k_authed.rb
cp $2 app/controllers/k_orders_controller.rb
timeout 110 /tmp/run.sh $PWD rbs >/tmp/try_$1.log 2>&1
timeout 110 /tmp/run.sh $PWD check --no-baseline 2>&1 | grep "k_orders" | cut -c1-200 | sed "s/^/$1 /"
