# An app's own `expect` may hand what it takes to anything, and the `to`
# after it mixes in what it is given.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/models/matched_stamp.rb" => "module MatchedStamp\n  def stamp = @mark = \"s\"\n  def held = @mark\nend\n",
    "app/models/matched_card.rb" => "class MatchedCard\n  include MatchedStamp\n  def mark = @mark\nend\n",
    "app/models/matched_box.rb" => "class MatchedBox\n  def initialize\n    @mark = 1\n  end\n  def mark = @mark\nend\n",
    "spec/matched_spec.rb" => <<~RUBY
      def expect(host) = Struct.new(:host) { def to(mod) = host.include(mod) }.new(host)
      def include(mod) = mod

      RSpec.describe MatchedBox do
        it("has a mark") { expect(MatchedBox).to include(MatchedStamp) }
      end
    RUBY
  }
}.freeze
CASES = [
  ["an expect of the app's own", "box = MatchedBox.new; box.singleton_class.include(MatchedStamp); box.stamp; box.mark", '"s"', "MatchedBox#mark"]
].freeze
