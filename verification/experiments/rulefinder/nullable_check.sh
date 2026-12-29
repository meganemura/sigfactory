#!/bin/sh
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -f "$tmp/Test.lean"; rmdir "$tmp"' EXIT
ruby query_shop.rb
for generator in nullable fetch block_fetch yield_index boolean_probes values_at aliases ranks pairs pair_rows endpoints partial filter_end uncertain correlated retained_fetch fallback_bounds shared_bounds interleaved joint requests predicates singleton selection_masks uniq_masks other_probes middle_keys param_guards flash_write error_chain index_text permit_chain where_not join_rows index_compare predicate_transfer break_window event_selection; do
  ruby "$generator.rb" > "$tmp/Test.lean"
  if [ "$generator" = ranks ]; then ruby groups.rb >> "$tmp/Test.lean"; fi
  if [ "$generator" = requests ]; then ruby reuse.rb >> "$tmp/Test.lean"; fi
  grep -q '^theorem ' "$tmp/Test.lean"
  lean "$tmp/Test.lean"
done
ruby triple.rb
lean Cuts.lean
