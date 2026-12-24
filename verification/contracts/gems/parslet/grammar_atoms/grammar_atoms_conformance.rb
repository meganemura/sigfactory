# frozen_string_literal: true

# Writes a grammar of its own with the locked Parslet, one word at a
# time, and hands the contract the class of what each gave.

require_relative "../../../conformance"

Contracts::Conformance.run("grammar_atoms", on: :archives, dependencies_of: %w[parslet]) do |check|
  require "parslet"
  grammar = Class.new { include Parslet }.new
  name = ->(atom) { atom.class.name.split("::").last }
  starts = {
    "str" => -> { grammar.send(:str, "crate") }, "any" => -> { grammar.send(:any) }, "match with a text" => -> { grammar.send(:match, "[a-z]") },
    "match alone" => -> { grammar.send(:match) }, "match alone, then []" => -> { grammar.send(:match)["a-z"] }
  }
  text = Parslet.str("a")
  words = lambda do |atom|
    { "repeat" => [1], "maybe" => [], "ignore" => [], ">>" => [text], "|" => [text], "absent?" => [], "present?" => [], "as" => [:crate], "capture" => [:crate] }
      .to_h { |word, arguments| [word, name.call(check.observing { atom.public_send(word, *arguments) })] }
  end
  below = { ">>" => Class.new(Parslet::Atoms::Sequence), "|" => Class.new(Parslet::Atoms::Alternative) }
  check.saw(
    "starts" => starts.transform_values { |start| name.call(check.observing(&start)) },
    "on a text" => words.call(text), "on a sequence" => words.call(text >> text), "on an alternative" => words.call(text | text),
    "on a class below" => below.to_h { |word, owner| [word, check.observing { owner.new(text).public_send(word, text) }.instance_of?(owner)] }
  )
end
