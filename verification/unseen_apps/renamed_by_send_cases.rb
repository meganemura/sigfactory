# frozen_string_literal: true

# A second name of a method that defines methods, given by a send of alias_method. In the form of bin/probe.
pad = ->(line, use = "Pad.make(:held) { 1 }") { "class Pad\n  WORD = \"define_methods\".chomp(\"s\")\n  def held = \"a\"\n  class << self\n    #{line}\n  end\nend\nclass PadUse\n  def self.go = #{use}\nend\n" }
run = "(PadUse.go; Pad.new.held)"
CASES = [
  ["right", pad.("", "nil"), run, "Pad#held"],
  ["by the name", pad.("alias_method :make, WORD"), run, "Pad#held"],
  ["by a send", pad.("send(:alias_method, :make, WORD)"), run, "Pad#held"],
  ["by a public send", pad.("public_send(:alias_method, :make, WORD)"), run, "Pad#held"],
  ["by a method object", pad.("method(:alias_method).call(:make, WORD)"), run, "Pad#held"],
  ["by a bound method", pad.("Module.instance_method(:alias_method).bind_call(self, :make, WORD)"), run, "Pad#held"]
].freeze
