# frozen_string_literal: true

require_relative "reach"

def join_sites(src)
  rows = []
  chains(src) do |pair, p, s|
    next unless pair == %i[map join]
    next rows << :excluded if !p.receiver || p.safe_navigation? || s.safe_navigation? ||
                              !args(p).empty? || s.block
    sep = args(s)
    next rows << :excluded unless sep.empty? || (sep.one? && sep.first.is_a?(Prism::StringNode))
    b = p.block
    if b.is_a?(Prism::BlockNode)
      abrupt = false
      walk(b) { |n| abrupt = true if n.is_a?(Prism::BreakNode) }
      rows << (abrupt ? :possible_break : (sep.empty? ? :original : :separator))
    elsif b.is_a?(Prism::BlockArgumentNode) && b.expression.is_a?(Prism::SymbolNode)
      rows << (sep.empty? ? :symbol : :symbol_separator)
    else
      rows << :excluded
    end
  end
  rows
end

raise unless join_sites(<<~SHOP) == %i[original separator symbol symbol_separator possible_break excluded excluded excluded]
  [1].map { 1 }.join
  [1].map { 1 }.join(" ")
  [1].map(&:to_s).join
  [1].map(&:to_s).join(" ")
  [1].map { break 1 }.join
  [1].map(&block).join
  xs&.map { 1 }.join
  xs.map { 1 }.join(sep)
SHOP

rows = []
files(ARGV.fetch(0)) { |f, src| rows.concat(join_sites(src)) if f.start_with?("app/", "lib/") }
p rows.tally
