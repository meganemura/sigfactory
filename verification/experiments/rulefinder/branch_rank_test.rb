# frozen_string_literal: true

require_relative "branch_rank"

g = BranchRank.new
{
  "if flag; charge; else; refund; end" => :pair,
  "unless flag; refund; else; charge; end" => :pair,
  "flag ? refund : charge" => :pair,
  "charge if flag" => :missing,
  "if flag; return refund; else; charge; end" => :transfer,
  "if flag; charge; elsif test; refund; end" => :elsif,
  "flag ? charge : nil" => :noncall,
  "flag ? charge : obj&.refund" => :safe
}.each do |src, expected|
  parsed = Prism.parse(src)
  raise unless parsed.success?
  kind, pair = g.arms(parsed.value.statements.body.first)
  raise unless kind == expected && pair == (expected == :pair ? %i[charge refund] : nil)
end
g.visit(Prism.parse(<<~SHOP).value)
  class Shop
    def settle
      flag ? ignored : dropped
      @payment = flag ? charge : refund
      @payment = flag ? refund : charge
      nil
    end
  end
SHOP
raise unless g.pairs == { %i[charge refund] => Set[[:f, "Shop", "@payment"]] }
