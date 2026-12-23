# frozen_string_literal: true

# The object that a method of a module hands on (SelfArguments): one that has
# the module, so the reader's parameter has the module as its type, unless a
# text may carry the method to an object without it. MS1 is the control. An
# expression runs without the app, so it writes the class it needs.
reader = ->(name) { "class #{name}Reader\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n" }
SHOP = {
  "write" => {
    "app/models/plain_reader.rb" => reader.("Plain"),
    "app/helpers/plain_helper.rb" => "module PlainHelper\n  def handed_plain = PlainReader.new(self)\nend\n",
    "app/models/named_reader.rb" => reader.("Named"),
    "app/helpers/named_helper.rb" => "module NamedHelper\n  def handed_named = NamedReader.new(self)\nend\n",
    "app/models/named_taker.rb" => "class NamedTaker\n  include NamedHelper\n  def self.lend(other) = other.define_method(:lent, new.method(:handed_named))\nend\nclass NamedTaker::Low\nend\nNamedTaker.lend(NamedTaker::Low)\n",
    "app/models/moved_reader.rb" => reader.("Moved"),
    "app/helpers/moved_helper.rb" => "module MovedHelper\n  def handed_moved = 1.instance_exec { MovedReader.new(self) }\nend\n"
  }
}.freeze
CASES = [
  ["MS1 a helper", nil, "module PlainHelper; end; Object.new.extend(PlainHelper)", "PlainReader#initialize(item)"],
  ["MS2 a method object given to another class", nil, "class NamedTaker; class Low; end; end; NamedTaker::Low.new", "NamedReader#initialize(item)"],
  ["MS3 a block that runs on another object", nil, "1", "MovedReader#initialize(item)"]
].freeze
