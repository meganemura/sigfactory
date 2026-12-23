# frozen_string_literal: true

# Code in a string that a call runs may take the name of a method from a
# value. No word of the string is the name then, so every private method
# stays untyped.
SHOP = {
  "write" => {
    "app/models/kept_item.rb" => "class KeptItem\n  def one = keep(1)\n\n  class_eval(\"def go(other, name) = other.send(name, :odd)\")\n\n  private\n\n  def keep(item)\n    @kept = item\n  end\nend\n"
  }
}.freeze
CASES = [
  ["SD1 a computed send in a string", nil, ":odd", "KeptItem#keep"]
].freeze
