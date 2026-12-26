# frozen_string_literal: true

# A module that Object holds stands above every class, so a method of any class
# with the same name may answer for the module's. bin/probe-mutate found the
# form from a case of script-includes.
loud = "module Loud\n  def title = 1\nend\n"
crate = ->(held = "") { "class Crate\n#{held}  def title = [1]\nend\n" }

CASES = [
  ["control: included in the class", "#{loud}#{crate.("  include Loud\n")}", "Crate.new.title", "Loud#title"],
  ["control: no other body", "#{loud}include Loud\n", "1.title", "Loud#title"],
  ["included in an open Object", "#{loud}class Object\n  include Loud\nend\n#{crate.()}", "Crate.new.title", "Loud#title"],
  ["Object.include", "#{loud}Object.include Loud\n#{crate.()}", "Crate.new.title", "Loud#title"],
  ["included at the top", "#{loud}include Loud\n#{crate.()}", "Crate.new.title", "Loud#title"]
].freeze
