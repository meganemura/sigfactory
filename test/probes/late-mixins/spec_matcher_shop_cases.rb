# RSpec's matcher `include` mixes nothing in, so the variables of the app's
# modules keep the types of the classes that hold the module.
# [name, expression, run-time value, target]
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/models/matched_stamp.rb" => "module MatchedStamp\n  def stamp = @mark = \"s\"\n  def held = @mark\nend\n",
    "app/models/matched_card.rb" => "class MatchedCard\n  include MatchedStamp\n  def mark = @mark\nend\n",
    "app/models/matched_box.rb" => "class MatchedBox\n  def initialize\n    @mark = 1\n  end\n  def mark = @mark\nend\n",
    "spec/matched_spec.rb" => <<~RUBY
      RSpec.describe MatchedBox do
        it("has a mark") { expect(MatchedBox.new.mark.to_s).to include(MatchedCard.new.mark.to_s) }
      end
    RUBY
  }
}.freeze
CASES = [
  ["a variable of a module", "card = MatchedCard.new; card.stamp; card.mark", '"s"', "MatchedCard#mark"],
  ["the same name on another class", "MatchedBox.new.mark", "1", "MatchedBox#mark"]
].freeze
