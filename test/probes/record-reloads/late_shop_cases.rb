# A definition that the boot does not run, on one record and on a class.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]]
    def r0 = Coupon.first!.tap { |each| each.define_singleton_method(:reload) { |*| :odd } }.reload
    def r1 = (Comment.define_method(:reload) { |*| :odd }; Comment.first!.reload)

  RUBY
}.freeze
CASES = [
  ["one record's own reload", nil, ":odd", "Customer#r0"],
  ["a reload defined after the boot", nil, ":odd", "Customer#r1"]
].freeze
