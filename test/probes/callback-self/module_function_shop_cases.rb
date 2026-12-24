# frozen_string_literal: true

# `module_function` gives the module itself a copy of the defs it names, or of
# those that follow it, whose self is then the module. A module whose defs no
# call of it is for keeps the type.
reader = ->(name) { "class #{name}\n  def initialize(item) = @item = item\n  def told = @item.to_s\nend\n" }
SHOP = {
  "write" => {
    "app/models/kept_reader.rb" => reader.("KeptReader"),
    "app/models/named_reader.rb" => reader.("NamedReader"),
    "app/models/below_reader.rb" => reader.("BelowReader"),
    "app/models/texted_reader.rb" => reader.("TextedReader"),
    "app/helpers/kept_helper.rb" => "module KeptHelper\n  def handed_kept = KeptReader.new(self)\nend\n",
    "app/helpers/named_helper.rb" => "module NamedHelper\n  def handed_named = NamedReader.new(self)\n  module_function \"handed_named\"\nend\n",
    "app/helpers/below_helper.rb" => "module BelowHelper\n  module_function\n\n  def handed_below = BelowReader.new(self)\nend\n",
    "app/helpers/texted_helper.rb" => "module TextedHelper\n  def handed_texted = TextedReader.new(self)\nend\n",
    "app/models/texted_taker.rb" => "class TextedTaker\n  def self.lend = TextedHelper.module_eval { module_function :handed_texted }\nend\n"
  }
}.freeze
CASES = [
  ["MF no call is for it", nil, "module KeptHelper; end; Object.new.extend(KeptHelper)", "KeptReader#initialize(item)"],
  ["MF named by a string", nil, "module NamedHelper; end; NamedHelper", "NamedReader#initialize(item)"],
  ["MF below the call", nil, "module BelowHelper; end; BelowHelper", "BelowReader#initialize(item)"],
  ["MF from another file", nil, "module TextedHelper; end; TextedHelper", "TextedReader#initialize(item)"]
].freeze
