# frozen_string_literal: true

# What the top of a text mixes in goes into Object. It stands behind the
# methods of every other class, and ahead of what a super reaches, of a
# module that Object holds already, and of a def at the top.
LOUD = "module Loud\n  def title = 1\nend\n"
CASES = [
  ["a class with a method of the name", "#{LOUD}include Loud\nclass Crate\n  def title = \"a\"\nend", "Crate.new.title", "Crate#title"],
  ["a class below it", "#{LOUD}include Loud\nclass Crate\n  def title = \"a\"\nend\nclass Box < Crate\n  def label = title\nend", "Box.new.label", "Box#label"],
  ["a super", "#{LOUD}include Loud\nclass Crate\n  def title = super\nend", "Crate.new.title", "Crate#title"],
  ["a super beside a class of the same name", "#{LOUD}include Loud\nclass Base\n  def other = \"a\"\nend\nclass Crate < Base\n  def title = super\n  def label = title\nend", "Crate.new.label", "Crate#label"],
  ["a module that Object holds already", "module Named\n  def title = \"a\"\nend\n#{LOUD}include Named\ninclude Loud\nclass Crate\n  include Named\nend", "Crate.new.title", "Named#title"],
  ["a def at the top", "def title = \"a\"\n#{LOUD}extend Loud\n", "TOPLEVEL_BINDING.receiver.title", "Object#title"],
  ["a text that a class runs", "#{LOUD}class Crate\n  def title = \"a\"\nend\nclass Box < Crate\nend\nBox.class_eval([\"include\", \"Loud\"].join(\" \"))", "Box.new.title", "Crate#title"],
  ["a singleton class at the top", "#{LOUD}class Crate\n  def title = \"a\"\nend\nCRATE = Crate.new\nclass << CRATE\n  include Loud\nend", "CRATE.title", "Crate#title"],
  ["a block", "#{LOUD}class Crate\n  def title = \"a\"\nend\nclass Box < Crate\nend\nBox.class_eval { include Loud }", "Box.new.title", "Crate#title"]
].freeze
