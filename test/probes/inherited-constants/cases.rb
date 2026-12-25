# frozen_string_literal: true

# A class includes a module by a short name that Ruby finds in the class
# above, and the module writes a variable of the class. bin/probe-mutate found
# the form from a case of write-places.
kept = ->(short, above: " < Shed") { "class Shed\n  module Keeps\n    def w = @x = \"s\"\n  end\nend\nclass Q#{above}\n  include #{short}\n  def initialize = @x = 1\nend\n" }
run = "q = Q.new; q.w; q.instance_variable_get(:@x)"

CASES = [
  ["control: the whole name", kept.("Shed::Keeps"), run, "Q@x"],
  ["control: the whole name, no class above", kept.("Shed::Keeps", above: ""), run, "Q@x"],
  ["the short name", kept.("Keeps"), run, "Q@x"]
].freeze
