# frozen_string_literal: true

# The macro of a concern makes methods that send the names it is given. A
# method object carries it to a class that never has the concern.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/carried_priced.rb" => "module CarriedPriced\n  extend ActiveSupport::Concern\n  class_methods do\n    def priced(*fields)\n      fields.each { |field| define_method(\"\#{field}_x\") { |**all| self.send(field, **all) } }\n    end\n  end\nend\n",
    "app/models/carried_box.rb" => "class CarriedBox\n  include CarriedPriced\n  priced :size\n  def size = 1\nend\n",
    "app/models/carried_crate.rb" => "class CarriedCrate\n  def self.kept = new.run\n  def run = fill(\"a\")\n  def title = \"a\"\n\n  private\n\n  def fill(item) = item.to_s\nend\n",
    "app/models/carried_late.rb" => "class CarriedLate\n  def go = CarriedBox.method(:priced).unbind.bind_call(CarriedCrate, :\"fi\#{:ll}\")\nend\n"
  }
}.freeze
CASES = [
  ["the macro on another class", nil, "{ k: 1 }", "CarriedCrate#fill(item)"],
  ["right, a method that takes nothing", nil, "\"a\"", "CarriedCrate#title"]
].freeze
