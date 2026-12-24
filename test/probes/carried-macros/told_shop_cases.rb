# frozen_string_literal: true

# The macro of a concern makes methods that send the names it is given. A
# string of code gives another class the concern.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/told_priced.rb" => "module ToldPriced\n  extend ActiveSupport::Concern\n  class_methods do\n    def priced(*fields)\n      fields.each { |field| define_method(\"\#{field}_x\") { |**all| self.send(field, **all) } }\n    end\n  end\nend\n",
    "app/models/told_box.rb" => "class ToldBox\n  include ToldPriced\n  priced :size\n  def size = 1\nend\n",
    "app/models/told_crate.rb" => "class ToldCrate\n  def self.kept = new.run\n  def run = fill(\"a\")\n  def title = \"a\"\n\n  private\n\n  def fill(item) = item.to_s\nend\n",
    "app/models/told_late.rb" => "class ToldLate\n  def go = ToldCrate.class_eval(\"include ToldPriced; priced :\\\"fi\\\#{:ll}\\\"\")\nend\n"
  }
}.freeze
CASES = [
  ["the macro on another class", nil, "{ k: 1 }", "ToldCrate#fill(item)"],
  ["right, a method that takes nothing", nil, "\"a\"", "ToldCrate#title"]
].freeze
