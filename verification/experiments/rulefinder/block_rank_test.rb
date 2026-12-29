# frozen_string_literal: true

require_relative "block_rank"

g = BlockRank.new
{
  "xs.map { discard; price }" => [:value, %i[price map]],
  "xs.each { price }" => [:ignored, %i[price each]],
  "xs.select { price }" => [:predicate, %i[price select]],
  "xs.custom { price }" => [:unknown, %i[price custom]],
  "xs.map(&:price)" => [:indirect, nil],
  "xs.map { next if flag; price }" => [:transfer, nil],
  "xs.map { break other; price }" => [:transfer, nil],
  "xs.map { self.label = price }" => [:noncall, nil]
}.each do |src, expected|
  parsed = Prism.parse(src)
  raise unless parsed.success?
  raise unless g.classify_block(parsed.value.statements.body.first) == expected
end
g.visit(Prism.parse("class Shop; def sell; xs.map { price }; xs.each { label }; end; end").value)
raise unless g.tails.fetch([:r, "Shop", "sell"]) == Set[[:ignored, %i[label each]]]
