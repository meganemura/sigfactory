# frozen_string_literal: true

require_relative "sites"

def classify(body)
  source = "class Shop\n def read(rows)\n#{body}\n end\nend"
  parsed = Prism.parse(source)
  raise unless parsed.success?

  visitor = ReceiverSites.new
  visitor.visit(parsed.value)
  visitor.groups.sort.map(&:last)
end

examples = {
  "rows.method" => [1],
  "rows.each { |r| r.method }" => [2],
  "rows.map { _1.method }" => [4],
  "rows.map { |a,b| b.method }" => [8],
  "rows.each { |r| rows.each { r.method } }" => [2],
  "rows.each { |r| rows.each { |r,i| r.method } }" => [8],
  "rows.each { |r| -> { r.method } }" => [2],
  "rows.each { |r| ->(r) { r.method } }" => [1],
  "rows.each { |r| def nested(r) = r.method }" => [1],
  "rows.each { |r| r.method(:name) }" => [],
  "rows.each { |r| r.method {} }" => [],
  "rows.map { [_1.method, _2.method] }" => [1, 1]
}
examples.each do |source, expected|
  raise source unless classify(source) == expected
end
puts "#{examples.size} binding examples"
