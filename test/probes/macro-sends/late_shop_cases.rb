# frozen_string_literal: true

# The macro of a concern (cases.rb), as `class_methods do` gives it to the
# classes that include the concern, where a method also gives it to a class
# while the app runs.
PRICED = "module MacroPriced\n  extend ActiveSupport::Concern\n  class_methods do\n    def priced(*fields)\n      fields.each { |field| define_method(\"\#{field}_x\") { |**all| self.send(field, **all) } }\n    end\n  end\nend\n"
fill = ->(name, more = "") { "class #{name}\n#{more}  def self.kept = new.run\n  def run = fill(\"a\")\n\n  private\n\n  def fill(item) = item.to_s\nend\n" }
FILES = {
  "macro_priced" => PRICED,
  "macro_box" => "class MacroBox\n  include MacroPriced\n  priced :size\n  def size = 1\nend\n",
  "macro_crate" => fill.("MacroCrate"),
  "macro_with" => fill.("MacroWith", "  include MacroPriced\n  priced :\"fi\#{:ll}\"\n"),
  "macro_base" => "class MacroBase\n  include MacroPriced\nend\n",
  "macro_below" => fill.("MacroBelow < MacroBase", "  priced :\"fi\#{:ll}\"\n"),
  "macro_above" => fill.("MacroAbove"),
  "macro_over" => "class MacroOver < MacroAbove\n  include MacroPriced\n  priced :\"fi\#{:ll}\"\nend\n",
  "macro_fills" => "module MacroFills\n  def run = fill(\"a\")\n\n  private\n\n  def fill(item) = item.to_s\nend\n",
  "macro_mixed" => "class MacroMixed\n  include MacroFills\n  include MacroPriced\n  priced :\"fi\#{:ll}\"\n  def self.kept = new.run\nend\n",
  "macro_late" => "class MacroLate\n  def self.put(on) = on.extend(MacroPriced::ClassMethods)\n  def go = (MacroLate.put(MacroExtends); MacroExtends.priced(:\"fi\#{:ll}\"))\nend\n",
  "macro_extends" => fill.("MacroExtends")
}.freeze
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => FILES.transform_keys { "app/models/#{_1}.rb" } }.freeze
CASES = [["another class", nil, "\"a\"", "MacroCrate#fill(item)"]] +
        { "that includes it" => "MacroWith", "below one that includes it" => "MacroBelow", "above one that includes it" => "MacroAbove", "that extends its class methods" => "MacroExtends" }
        .map { |name, owner| ["a class #{name}", nil, "{ k: 1 }", "#{owner}#fill(item)"] } + [["a module of a class that includes it", nil, "{ k: 1 }", "MacroFills#fill(item)"]]
