# An `include` in a block of an expectation is no matcher: the block may run
# in any class.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/models/matched_stamp.rb" => "module MatchedStamp\n  def stamp = @mark = \"s\"\n  def held = @mark\nend\n",
    "app/models/matched_card.rb" => "class MatchedCard\n  include MatchedStamp\n  def mark = @mark\nend\n",
    "app/models/matched_box.rb" => "class MatchedBox\n  def initialize\n    @mark = 1\n  end\n  def mark = @mark\nend\n",
    "spec/matched_spec.rb" => <<~RUBY
      RSpec.describe MatchedBox do
        it("has a mark") { expect(MatchedBox).to satisfy { |box| box.class_exec(MatchedStamp) { |mod| include(mod) } } }
      end
    RUBY
  }
}.freeze
CASES = [
  ["a module included in a block", "box = MatchedBox.new; box.singleton_class.include(MatchedStamp); box.stamp; box.mark", '"s"', "MatchedBox#mark"]
].freeze
