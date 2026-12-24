# frozen_string_literal: true

# The contract of the atoms a Parslet grammar is made of: `str("a")`,
# `match("[a-z]")`, and what `>>`, `|`, `repeat`, `as`, and the others
# make of them. Each gives a new object of one class of Parslet's.
# README.md beside this file says what it stands on.
#
# Boundary: the pipeline writes no signature from it. Only the gem does,
# where the booted app holds the reviewed bodies.

require_relative "../../../contract"

module Contracts
  class GrammarAtoms < Contract
    about "Each word of a Parslet grammar gives a new atom of one class, whatever atom it is called on."

    # The markers are written out: premises are read from the text, with no
    # interpolation.
    stands_on "parslet",
      "lib/parslet.rb" => [
        "Parslet#str: Atoms::Str.new(str)",
        "Parslet#any: Atoms::Re.new('.')",
        "Parslet#match: return DelayedMatchConstructor.new unless str",
        "Parslet#match: return Atoms::Re.new(str)",
        'Parslet::DelayedMatchConstructor#[]: Atoms::Re.new("[" + str + "]")'
      ],
      "lib/parslet/atoms/dsl.rb" => [
        "Parslet::Atoms::DSL#repeat: Parslet::Atoms::Repetition.new(self, min, max)",
        "Parslet::Atoms::DSL#maybe: Parslet::Atoms::Repetition.new(self, 0, 1, :maybe)",
        "Parslet::Atoms::DSL#ignore: Parslet::Atoms::Ignored.new(self)",
        "Parslet::Atoms::DSL#>>: Parslet::Atoms::Sequence.new(self, parslet)",
        "Parslet::Atoms::DSL#|: Parslet::Atoms::Alternative.new(self, parslet)",
        "Parslet::Atoms::DSL#absent?: Parslet::Atoms::Lookahead.new(self, false)",
        "Parslet::Atoms::DSL#present?: Parslet::Atoms::Lookahead.new(self, true)",
        "Parslet::Atoms::DSL#as: Parslet::Atoms::Named.new(self, name)",
        "Parslet::Atoms::DSL#capture: Parslet::Atoms::Capture.new(self, name)"
      ],
      "lib/parslet/atoms/sequence.rb" => ["Parslet::Atoms::Sequence#>>: self.class.new(* @parslets+[parslet])"],
      "lib/parslet/atoms/alternative.rb" => ["Parslet::Atoms::Alternative#|: self.class.new(*@alternatives + [parslet])"]
    at_run_time "the text, the name, and the other atom that a word is given", :argument
    observed_by "grammar_atoms_conformance", on: :archives
    assumes "no file of the application gives a class of Parslet::Atoms a new of its own"

    ATOMS = "::Parslet::Atoms"
    MATCH = "() -> ::Parslet::DelayedMatchConstructor | (::String str) -> #{ATOMS}::Re | (?untyped str) -> untyped".freeze

    # match with a value of no known type stays untyped: nil gives the
    # object that waits for `[...]`.
    TYPES = {
      "Parslet#str" => "(untyped str) -> #{ATOMS}::Str",
      "Parslet#any" => "() -> #{ATOMS}::Re",
      "Parslet#match" => MATCH,
      "Parslet::DelayedMatchConstructor#[]" => "(untyped str) -> #{ATOMS}::Re",
      "Parslet::Atoms::DSL#repeat" => "(?untyped min, ?untyped max) -> #{ATOMS}::Repetition",
      "Parslet::Atoms::DSL#maybe" => "() -> #{ATOMS}::Repetition",
      "Parslet::Atoms::DSL#ignore" => "() -> #{ATOMS}::Ignored",
      "Parslet::Atoms::DSL#>>" => "(untyped parslet) -> #{ATOMS}::Sequence",
      "Parslet::Atoms::DSL#|" => "(untyped parslet) -> #{ATOMS}::Alternative",
      "Parslet::Atoms::DSL#absent?" => "() -> #{ATOMS}::Lookahead",
      "Parslet::Atoms::DSL#present?" => "() -> #{ATOMS}::Lookahead",
      "Parslet::Atoms::DSL#as" => "(untyped name) -> #{ATOMS}::Named",
      "Parslet::Atoms::DSL#capture" => "(untyped name) -> #{ATOMS}::Capture",
      "Parslet::Atoms::Sequence#>>" => "(untyped parslet) -> instance",
      "Parslet::Atoms::Alternative#|" => "(untyped parslet) -> instance"
    }.freeze
    TYPES.each { |name, type| gives name, type, by: [name] }

    # What the conformance must see: the class of what each word gives, on
    # a text, on a sequence, and on an alternative, and the class that
    # each start of a grammar gives.
    STARTS = { "str" => "Str", "any" => "Re", "match with a text" => "Re", "match alone" => "DelayedMatchConstructor", "match alone, then []" => "Re" }.freeze
    WORDS = { "repeat" => "Repetition", "maybe" => "Repetition", "ignore" => "Ignored", ">>" => "Sequence", "|" => "Alternative",
              "absent?" => "Lookahead", "present?" => "Lookahead", "as" => "Named", "capture" => "Capture" }.freeze
    SEEN = { "starts" => STARTS, "on a text" => WORDS, "on a sequence" => WORDS, "on an alternative" => WORDS,
             "on a class below" => { ">>" => true, "|" => true } }.freeze

    def self.write(page)
      page.observed(**SEEN)
    end

    # Lean decides what the conformance saw against the model.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = { "on a text" => ".str", "on a sequence" => ".sequence", "on an alternative" => ".alternative" }.flat_map do |label, atom|
        NAMES.map { |word, name| lean.tuple(atom, name, kind(seen.fetch(label)[word])) }
      end
      lean.decide "agrees", lean.list(rows), about: "Each word gave an atom of the model's class on each kind of atom."
    end

    NAMES = { "repeat" => ".repeat", "maybe" => ".maybe", "ignore" => ".ignore", ">>" => ".andThen", "|" => ".orElse",
              "absent?" => ".absent", "present?" => ".present", "as" => ".as", "capture" => ".capture" }.freeze
    KINDS = { "Repetition" => ".repetition", "Ignored" => ".ignored", "Sequence" => ".sequence", "Alternative" => ".alternative",
              "Lookahead" => ".lookahead", "Named" => ".named", "Capture" => ".capture" }.freeze
    private_constant :NAMES, :KINDS

    # A class that no word gives is written as the text's, which no word
    # gives either, so Lean refuses it.
    def self.kind(seen) = KINDS.fetch(seen, ".str")

    def self.examples(probe, _report)
      atoms = %w[Str Re Sequence].map { "    class #{_1}\n    end\n" }.join
      probe.with(ruby: "module Grammar\nend\n", rbs: <<~RBS)
        module Parslet
          class DelayedMatchConstructor
          end
          module Atoms
        #{atoms}  end
        end
        module Grammar
          def self.match: #{MATCH}
          def self.str: #{TYPES.fetch("Parslet#str")}
        end
      RBS
      probe.accepts 'Grammar.match("a")', as: "::Parslet::Atoms::Re"
      probe.refuses 'Grammar.match("a")', as: "::String"
      probe.accepts "Grammar.match", as: "::Parslet::DelayedMatchConstructor"
      probe.refuses "Grammar.match", as: "::Parslet::Atoms::Re"
      probe.refuses 'Grammar.str("a")', as: "::Parslet::Atoms::Sequence"
    end
  end
end
