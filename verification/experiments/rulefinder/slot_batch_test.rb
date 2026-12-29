# frozen_string_literal: true

require_relative "slot_batch"

{
  'xs.map { _1 }.join(",")' => :eligible,
  'xs.map { _1 }.join(separator)' => :outside_contract,
  'xs.map { break obj }.join' => :break,
  'xs&.map { _1 }&.join' => :dispatch,
  'return 3 if flag; xs.map { _1 }.join' => :exit_coverage
}.each do |src, expected|
  graph = SlotRank.new
  parsed = Prism.parse("class Shop; def label; #{src}; end; end")
  raise unless parsed.success?
  graph.visit(parsed.value)
  id = [:r, "Shop", "label"]
  raise unless screen(graph, id, %i[map join], Set[id]) == expected
end

replacement = Object.new
def replacement.join(*) = 42
raise unless [1].map { break replacement }.join(",") == 42
