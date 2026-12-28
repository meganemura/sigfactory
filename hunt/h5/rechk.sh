for n in $@; do (timeout 115 /tmp/run.sh /tmp/try_$n check --no-baseline 2>&1 | grep "k_\|rror (\|sigfactory/lib" | grep -v "routes\|Empty" | cut -c1-200 | sed "s/^/$n /") & done; wait
