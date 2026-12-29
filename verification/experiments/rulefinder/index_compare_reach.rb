# frozen_string_literal: true

require_relative "reach"

def compare_sites(n, parent = nil, &emit)
  if n.is_a?(Prism::CallNode) && n.name == :== && n.receiver.is_a?(Prism::CallNode) && n.receiver.name == :[]
    lookup = n.receiver
    simple = !n.safe_navigation? && !lookup.safe_navigation? && !n.block && !lookup.block &&
             args(lookup).one? && args(n).one?
    known = %i[string_node array_node symbol_node integer_node nil_node].include?(args(n).first&.type)
    direct = %i[if_node unless_node while_node until_node].include?(parent&.type) && parent.predicate == n
    emit.call([simple, known, direct])
  end
  n.compact_child_nodes.each { compare_sites(_1, n, &emit) }
end

def compare_rows(src)
  result = Prism.parse(src)
  raise unless result.success?
  rows = []
  compare_sites(result.value) { rows << _1 }
  rows
end
raise unless compare_rows(<<~SHOP) == [[true,true,true],[true,false,false],[true,true,false],[false,true,false]]
  serve if params[:tea] == "tea"
  params[:tea] == unknown
  items[1] == nil
  items[1]&.==(nil)
SHOP
rows = []
files(ARGV.fetch(0)) { |f, s| rows.concat(compare_rows(s)) if f.start_with?("app/", "lib/") }
p rows.tally
