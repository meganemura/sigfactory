# A list that answers `merge` and what the record is asked, by a name that the
# text computes or hands on.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]],
    def self.hb0(attrs) = create(attrs).tap(&:code)
    def self.hb1(attrs) = create(attrs.merge(code: "a"))

  RUBY
  "write" => { "config/initializers/lists.rb" => "module Names\n  def self.add(name) = Array.alias_method(name, :itself)\nend\nNames.add(:code)\nArray.define_method(:merge_all) { |_| self }\nmodule Names\n  def self.copy(name) = Array.alias_method(name, :merge_all)\nend\nNames.copy(:merge)\n" }
}.freeze
CASES = [
  ["hb0 copied, asked", nil, "[]", "Coupon.hb0"],
  ["hb1 copied, merged", nil, "[]", "Coupon.hb1"]
].freeze
