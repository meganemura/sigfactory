# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../diagnosis"

module Sigfactory
  # Finds the refusals of a call on a value whose type the checker never found:
  #
  #     line = STYLES.reduce(line) { |styled, (mark, tag)| styled.gsub(mark, tag) }
  #
  # `reduce` gives back an `A`, the class of what it starts with. Where that is
  # untyped, the checker leaves the block's parameter at the `A` itself, spelled
  # `A(59)`, and refuses every call on it, a right name as a misspelled one. The
  # value is as untyped as the one it came from.
  #
  # A signature of the app may name a type parameter too, as in
  # `def twice: [A] (A) -> A`. In the body of that method the refusal is right:
  # any object may come. So a name that the app's signatures spell keeps its
  # refusals, wherever they stand.
  #
  # It is pure: a diagnostic and the texts of the app's signatures in. It knows
  # nothing of Steep or files.
  module UnsolvedValues
    CALLED = /\AType `([A-Z]\w*)\(\d+\)` does not have method `/ #: Regexp

    # @rbs diagnostic: Diagnostic
    # @rbs &signatures: () -> Array[String]
    #: (Diagnostic) { () -> Array[String] } -> bool
    def self.unsolved?(diagnostic)
      name = diagnostic.message[CALLED, 1] or return false

      yield.none? { |text| text.match?(/(?<![\w:])#{name}(?![\w:])/) }
    end
  end
end
