# A list with a `collect` of its own, which is what `create` gives for it, so
# what the record is asked for shows no record.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]],
    def self.hd0(attrs) = create(attrs).tap(&:code)

  RUBY
  "write" => { "app/models/rows.rb" => "class Rows < Array\n  def collect(&) = Other.new\n  class Other\n    def code = \"a\"\n  end\nend\n" }
}.freeze
CASES = [
  ["hd0 a list of a class of the app", nil, "\"other\"", "Coupon.hd0"]
].freeze
