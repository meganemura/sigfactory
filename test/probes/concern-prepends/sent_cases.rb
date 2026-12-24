# frozen_string_literal: true

# A send of a mixer's name is the call that it names, on what the text shows
# and on what it does not. In the form of bin/probe.
CRATE = "class Crate\n  def title = \"a\"\n  def size = 1\nend\nmodule Front\n  def size = 2\nend\nmodule Loud\n  def title = 1\nend\n"
CASES = [
  ["right, beside the names", "#{CRATE}Crate.prepend(Front)\n", "Crate.new.title", "Crate#title"],
  ["a module that a send mixes into the one in front", "#{CRATE}Front.send(:include, Loud)\nCrate.prepend(Front)\n", "Crate.new.title", "Crate#title"],
  ["one that a send mixes into what the text does not name", "#{CRATE}[Front].first.send(:include, Loud)\nCrate.prepend(Front)\n", "Crate.new.title", "Crate#title"],
  ["one by a choice", "#{CRATE}[Front].first.send(Loud ? :include : :prepend, Loud)\nCrate.prepend(Front)\n", "Crate.new.title", "Crate#title"],
  ["one written in place", "#{CRATE}[Front].first.include(Module.new { def title = 1 })\nCrate.prepend(Front)\n", "Crate.new.title", "Crate#title"],
  ["one written in place, by a send", "#{CRATE}[Front].first.send(:prepend, Module.new { def title = 1 })\nCrate.prepend(Front)\n", "Crate.new.title", "Crate#title"],
  ["one written in place with a def of a computed name", "#{CRATE}[Front].first.include(Module.new { define_method(\"tit\" + \"le\") { 1 } })\nCrate.prepend(Front)\n", "Crate.new.title", "Crate#title"],
  ["append_features by a send", "#{CRATE}Loud.send(:append_features, Front)\nCrate.prepend(Front)\n", "Crate.new.title", "Crate#title"]
].freeze
