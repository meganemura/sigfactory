# frozen_string_literal: true

# Code in a string that a call runs may call a private method by a name that
# no word of the string is, as a writer is called without its sign. The
# checker reads no string, so the parameters of the method stay untyped.
crate = ->(name, code) { "class #{name}\n  def one\n    self.held_#{name.downcase} = 1\n  end\n\n  #{code}\n\n  private\n\n  def held_#{name.downcase}=(item)\n    @kept = item\n  end\nend\n" }
SHOP = {
  "write" => {
    "app/models/plain.rb" => crate.("Plain", ""),
    "app/models/written.rb" => crate.("Written", "class_eval(\"def go\\n  self.held_written = :odd\\nend\")"),
    "app/models/either.rb" => crate.("Either", "class_eval(\"def go\\n  self.held_either ||= :odd\\nend\\ndef held_either = nil\")"),
    "app/models/several.rb" => crate.("Several", "class_eval(\"def go\\n  self.held_several, size = :odd, 1\\nend\")"),
    "app/models/looped.rb" => crate.("Looped", "class_eval(\"def go\\n  for self.held_looped in [:odd] do end\\nend\")"),
    "app/models/rescued.rb" => crate.("Rescued", "class_eval(\"def go\\n  raise ArgumentError\\nrescue => self.held_rescued\\n  1\\nend\")"),
    "app/models/base_crate.rb" => "class BaseCrate\n  def initialize(item)\n    @kept = item\n  end\n\n  def kept = @kept\n  def self.one = new(1)\n\n  eval(\"class EvalCrate < BaseCrate\\n  def initialize(item)\\n    super(:odd)\\n  end\\nend\")\nend\n"
  }
}.freeze
CASES = [
  ["SC1 only calls on self", nil, "1", "Plain#held_plain="],
  ["SC2 a writer", nil, ":odd", "Written#held_written="],
  ["SC3 a writer behind an or", nil, ":odd", "Either#held_either="],
  ["SC4 a writer among several", nil, ":odd", "Several#held_several="],
  ["SC5 a writer of a loop", nil, ":odd", "Looped#held_looped="],
  ["SC6 a writer of a rescue", nil, "ArgumentError.new", "Rescued#held_rescued="],
  ["SC7 a super to initialize", nil, ":odd", "BaseCrate#kept"]
].freeze
