# frozen_string_literal: true

require_relative "reach"

def permit_sites(src)
  rows = []
  chains(src) do |pair, p, s|
    next unless pair == %i[require permit]
    r = p.receiver
    plain = r.is_a?(Prism::CallNode) && r.name == :params && !r.receiver && !r.block &&
            args(r).empty? && args(p).one? && args(p).first.is_a?(Prism::SymbolNode) &&
            !p.block && !s.block && !p.safe_navigation? && !s.safe_navigation?
    rows << if !plain
              :outside
            elsif args(s).all? { _1.is_a?(Prism::SymbolNode) }
              :symbols
            elsif args(s).all? { |a| %i[symbol_node keyword_hash_node].include?(a.type) }
              :nested
            else
              :dynamic
            end
  end
  rows
end

raise unless permit_sites(<<~SHOP) == %i[symbols nested dynamic outside outside]
  params.require(:tea).permit(:size)
  params.require(:tea).permit(cups: [])
  params.require(:tea).permit(fields)
  params.require([:tea]).permit(:size)
  other.require(:tea).permit(:size)
SHOP
rows = []
files(ARGV.fetch(0)) { |f, s| rows.concat(permit_sites(s)) if f.start_with?("app/", "lib/") }
p rows.tally
