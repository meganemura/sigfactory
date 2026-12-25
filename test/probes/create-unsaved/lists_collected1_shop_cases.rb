# A list with a `collect` of its own, which is what `create` gives for it, so
# what the record is asked for shows no record.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]],
    def self.hd1(attrs) = create(attrs).tap(&:code)

  RUBY
  "write" => { "app/models/rows.rb" => "class Rows\n  def self.of(list) = list.tap { |one| one.define_singleton_method(:collect) { |&_| \"other\" } }\nend\n" }
}.freeze
CASES = [
  ["hd1 one list's own", nil, "\"other\"", "Coupon.hd1"]
].freeze
