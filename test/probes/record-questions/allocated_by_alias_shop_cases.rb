# frozen_string_literal: true

# A constant that a text gives a value itself may be any class, though
# another class has its name.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/maker.rb" => "class Maker\n  Row = Order\n  def fresh = Row.allocate.new_record?\nend\n",
    "app/models/other.rb" => "module Other\n  class Row\n  end\nend\n"
  }
}.freeze
CASES = [["allocated by an alias", nil, "nil", "Maker#fresh"]].freeze
