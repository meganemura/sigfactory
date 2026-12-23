# frozen_string_literal: true

# `self` as an argument is typed by the class around the call. Two forms where
# that is no type of the value. One booted shop a form (`ONLY` picks one).
# - A builder of Nokogiri's makes an element of any name it is called by, and
#   runs the block of the first such call on itself, so `xml.count { self }`
#   is the builder, though Array#count keeps self.
# - A generic class needs its arguments: `::Array` alone is refused by both
#   checkers in the signature that sigfactory writes.
KEEP = "class Keep\n  def initialize(x)\n    @x = x\n  end\n\n  def held = @x\nend\n"
FORMS = [
  ["control", { "app/models/q.rb" => "class Q\n  def go = Keep.new(self)\nend\n" }, "Keep.allocate"],
  ["a builder's count", { "app/models/q.rb" => "class Q\n  def go\n    kept = nil\n    xml = Nokogiri::XML::Builder.new\n    xml.count { kept = Keep.new(self) }\n    kept\n  end\nend\n" }, "Object.new"],
  ["Array opened", { "config/initializers/q.rb" => "class Array\n  def go = Keep.new(self)\nend\n" }, "[1]"]
].freeze
FORM = ENV["ONLY"] ? FORMS.find { _1[0] == ENV["ONLY"] } : FORMS.first
SHOP = { "write" => { "config/sigfactory.rb" => "Sigfactory.infer_types = true\n", "app/models/keep.rb" => KEEP }.merge(FORM[1]) }.freeze
CASES = [[FORM[0], nil, FORM[2], "Keep#held"]].freeze
