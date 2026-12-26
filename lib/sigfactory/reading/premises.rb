# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  module Reading
    # What a type read from the bodies of methods takes for granted, since no
    # text shows it. `sigfactory assumed` prints each sentence with the number
    # of types that may stand on it, and `Sigfactory.does_not_hold` with the
    # sentence takes those types away. docs/open-questions/reading-bodies.md
    # says where each fails in the applications that were measured.
    module Premises
      SENTENCES = {
        named_writes: "no library writes an instance variable by a name that it computes where its text shows neither the object nor how the name starts",
        constants: "no code gives a constant another value after the boot by a name that it computes",
        allocated: "no library makes an object with allocate, so that initialize never runs, where its text does not show the class, but for the records and connections of Rails",
        restored: "no library builds an object from data that holds in a variable what no text writes into it",
        single_objects: "no library gives an object a method or a module of its own after the boot that answers in place of its class's",
        hooks: "a module that a script includes at its top, and that the booted app does not hold, gives no class a method from its included hook",
        blocks: "no method_missing runs the block of a call that is named like an iterator of Ruby's on another object"
      }.freeze #: Hash[Symbol, String]
      # Without these the bodies are not read at all: any method may be
      # another one then.
      ALL = %i[single_objects hooks].freeze #: Array[Symbol]

      # The premises that the sentences name.
      # @rbs sentences: Array[String]
      #: (Array[String]) -> Set[Symbol]
      def self.withdrawn(sentences) = SENTENCES.select { |_, sentence| sentences.include?(sentence) }.keys.to_set
    end
  end
end
