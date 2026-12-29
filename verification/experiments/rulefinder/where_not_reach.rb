# frozen_string_literal: true

require_relative "reach"

def negative_sites(src)
  labels = []
  chains(src) do |pair, p, n|
    next unless pair == %i[where not]
    h = args(n).first
    if !args(p).empty? || p.block || n.block || p.safe_navigation? || n.safe_navigation? ||
       !args(n).one? || !h.is_a?(Prism::KeywordHashNode)
      labels << :outside
    elsif !h.elements.one?
      labels << :multiple
    else
      entry = h.elements.first
      type = nil
      type = entry.value.type if entry.is_a?(Prism::AssocNode) && entry.key.is_a?(Prism::SymbolNode)
      labels << case type
                when :nil_node then :null_test
                when :string_node, :integer_node, :true_node, :false_node, :symbol_node then :scalar_candidate
                else :other
                end
    end
  end
  labels
end

raise unless negative_sites(<<~SHOP) == %i[null_test scalar_candidate multiple other outside outside other]
  Shop.where.not(tea: nil)
  Shop.where.not(tea: "black")
  Shop.where.not(tea: nil, open: true)
  Shop.where.not(tea: options)
  Shop.where(open: true).not(tea: nil)
  Shop.where.not(options)
  Shop.where.not(**options)
SHOP
labels = []
files(ARGV.fetch(0)) { |f, s| labels.concat(negative_sites(s)) if f.start_with?("app/", "lib/") }
p labels.tally
