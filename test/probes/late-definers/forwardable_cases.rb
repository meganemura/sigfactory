# frozen_string_literal: true

# A call of Forwardable defines the names it is given, as define_method
# does, so it replaces a method the class already has.
# [name, source, run-time value, target]
CASES = [
  ["bodydeleg", "require \"forwardable\"\nclass Box\n  extend Forwardable\n  def initialize = (@x = [1])\n  def first = \"t\"\n  def label = first\n  def_delegator :@x, :first\nend\n", "Box.new.label", "Box#label"],
  ["latedeleg", "require \"forwardable\"\nclass Box\n  extend Forwardable\n  def initialize = (@x = [1])\n  def first = \"t\"\n  def label = first\nend\nBox.def_delegators :@x, :first\n", "Box.new.label", "Box#label"],
  ["lateinst", "require \"forwardable\"\nclass Box\n  extend Forwardable\n  def initialize = (@x = [1])\n  def first = \"t\"\n  def label = first\nend\nBox.instance_delegate(first: :@x)\n", "Box.new.label", "Box#label"],
].freeze
