#!/usr/bin/env bash
# Run from the repository root with a fresh private output directory.
set -euo pipefail
work=${1:?new output directory}
shift
test "$#" -gt 0 || { echo "Supply each disposable source directory" >&2; exit 2; }
mkdir -m 700 "$work"
export LEAN_PATH="$(cd "$work" && pwd)"
d=verification/experiments/table_closure
(cd verification/lean && lean -o "$LEAN_PATH/CoreRuby.olean" CoreRuby.lean)
(cd "$d" && lean -o "$LEAN_PATH/Closure.olean" Closure.lean && lean Prune.lean)
ruby -W0 -Ilib "$d/chain/graph_test.rb"
ruby "$d/chain/puzzle_test.rb"
ruby "$d/chain/minimum_test.rb"
ruby "$d/chain/family_test.rb"
ruby "$d/chain/contracts_test.rb"
ruby "$d/chain/unions_test.rb"
ruby "$d/chain/sharing_test.rb"
ruby "$d/chain/cover_test.rb"
ruby "$d/chain/permit_test.rb"
ruby "$d/chain/params_test.rb"
ruby "$d/chain/request_test.rb"
ruby "$d/chain/reads_test.rb"
ruby "$d/chain/pass_test.rb"
ruby "$d/chain/results_test.rb"
ruby "$d/chain/reach_test.rb"
ruby "$d/chain/assignment_test.rb"
ruby "$d/chain/preserve_test.rb"
ruby "$d/chain/arrays_test.rb"
ruby "$d/chain/consumers_test.rb"
ruby "$d/chain/relation_test.rb"
ruby "$d/chain/isolated_test.rb"
ruby "$d/chain/requirements_test.rb"
ruby "$d/chain/incoming_test.rb"
ruby "$d/chain/locals_test.rb"
ruby "$d/chain/combination_test.rb"
ruby "$d/chain/receivers_test.rb"
ruby "$d/chain/barriers_test.rb"
ruby "$d/chain/hidden_test.rb"
ruby "$d/chain/binding_test.rb"
ruby "$d/chain/unseen_test.rb"
ruby "$d/chain/selection_test.rb"
ruby "$d/chain/loss_test.rb"
ruby "$d/chain/exits_test.rb"
ruby "$d/chain/recursive_test.rb"
ruby "$d/chain/abrupt_test.rb"
ruby "$d/chain/responses_test.rb"
ruby "$d/chain/reviews_test.rb"
ruby "$d/chain/trade_test.rb"
ruby "$d/chain/backflow_test.rb"
ruby "$d/chain/path_uses_test.rb"
ruby "$d/chain/discovery_test.rb"
ruby "$d/chain/backbone_test.rb"
ruby "$d/chain/truth_test.rb"
ruby "$d/chain/choice_test.rb"
ruby "$d/chain/access_test.rb"
ruby "$d/chain/access_demand_test.rb"
ruby "$d/chain/writer_routes_test.rb"
ruby "$d/chain/writer_lookup_test.rb"
ruby "$d/chain/ordinary_test.rb"
ruby "$d/chain/resilience_test.rb"
(cd "$d" && lean chain/Receiver.lean && lean chain/Bounds.lean && lean chain/Joint.lean && lean chain/Union.lean && lean chain/Sharing.lean && lean chain/Cover.lean && lean chain/Permit.lean && lean chain/Params.lean && lean chain/Priority.lean && lean chain/Map.lean && lean -o "$LEAN_PATH/Reach.olean" chain/Reach.lean && lean chain/Grants.lean && lean chain/Ancestors.lean && lean chain/Binding.lean && lean chain/Lookup.lean && lean chain/Selection.lean && lean chain/Guard.lean && lean chain/Exits.lean && lean chain/Recursive.lean && lean chain/Abrupt.lean && lean -o "$LEAN_PATH/Assignment.olean" chain/Assignment.lean && lean chain/Responses.lean && lean chain/Reviews.lean && lean chain/Trade.lean && lean chain/Backflow.lean && lean chain/PathUses.lean && lean chain/Discovery.lean && lean chain/Backbone.lean && lean chain/Truth.lean && lean chain/Choice.lean && lean chain/Access.lean && lean chain/AccessDemand.lean && lean chain/WriterRoutes.lean && lean chain/WriterLookup.lean && lean chain/Ordinary.lean && lean chain/Resilience.lean && lean chain/Preserve.lean && lean -o "$LEAN_PATH/Arrays.olean" chain/Arrays.lean && lean chain/Relation.lean && lean chain/Requirements.lean && lean -o "$LEAN_PATH/Locals.olean" chain/Locals.lean && lean chain/Transfer.lean && lean chain/Family.lean)
ruby "$d/guards_test.rb"
ruby "$d/transfer_test.rb"
ruby "$d/roots_test.rb"
ruby "$d/renderer_test.rb"
ruby "$d/predicates_test.rb"
ruby "$d/mail_test.rb"
ruby "$d/rename_test.rb"
ruby "$d/response_test.rb"
ruby "$d/withdrawal_test.rb"
ruby "$d/source_slots_test.rb"
ruby "$d/nil_sites_test.rb"
ruby "$d/setup_reads_test.rb"
ruby "$d/setup_report_test.rb"
ruby "$d/keyword_views_test.rb"
ruby "$d/view_inventory_test.rb"
ruby "$d/config_control_test.rb"
ruby "$d/review_index_test.rb"
ruby "$d/control_report_test.rb"
if [[ -n "${SCARP:-}" ]]; then
  ruby "$d/bindings_test.rb"
  ruby "$d/record_test.rb"
  ruby -W0 -Ilib "$d/change_test.rb"
fi
(cd "$d" && lean Transfer.lean && lean Protocol.lean)
ruby "$d/compare_test.rb"
ruby "$d/counterexamples.rb"
ruby -W0 -Ilib "$d/rank.rb" "$@"
ruby -W0 -Ilib "$d/measure.rb" "$work/out" "$@"
ruby -W0 -Ilib "$d/ceiling.rb" "$@"
for file in "$work"/out/*.lean; do lean "$file"; done
(cd "$d/entry" && lean -o "$LEAN_PATH/Entry.olean" Entry.lean)
(cd "$d/fields" && lean -o "$LEAN_PATH/Fields.olean" Fields.lean)
for branch in entry fields; do
  ruby "$d/$branch/shop.rb"
  ruby "$d/$branch/pilot.rb" "$work/$branch" "$@"
done
for file in "$work"/entry/*.lean "$work"/fields/*/Stores.lean; do lean "$file"; done
