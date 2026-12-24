# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"

module Sigfactory
  # Whether a call that the checker refused still gives what its method
  # declares. The checker refuses `URI.parse(name)` where `name` may be nil,
  # and a refused call is no evidence for a result. But the nil decides only
  # whether the method raises: when the call gives a value, it is one of the
  # method's own.
  #
  # That is so for a method of Ruby's own signatures, which say every type a
  # method returns. A gem's method may give nil back for a nil, as a
  # sanitizer does, while its signature names the String alone. It is so
  # only for a value of nil and Ruby's plain classes: another object can
  # change what an operator gives, as `date + 5.hours` gives a time.
  #
  # It knows no checker. It reads types as the text a checker prints.
  module NilArguments
    # The one diagnostic about a value the method does not take.
    ID = "Ruby::ArgumentTypeMismatch" #: String

    # The classes whose values change no result of a method of Ruby's.
    PLAIN = %w[nil ::String ::Symbol ::Integer ::Float].freeze #: Array[String]

    ROOTS = [RBS::EnvironmentLoader::DEFAULT_CORE_ROOT, RBS::Repository::DEFAULT_STDLIB_ROOT].map { "#{_1.expand_path}/" }.freeze #: Array[String]

    # Whether a refused value is nil, or a plain one that may be nil.
    # @rbs type: String
    #: (String) -> bool
    def self.plain?(type)
      arms = type.delete_prefix("(").delete_suffix(")").split(" | ")
      arms = [*arms.map { _1.delete_suffix("?") }, "nil"] if type.end_with?("?")
      arms.include?("nil") && (arms - PLAIN).empty?
    end

    # The type of the refused value, as the diagnostic's first line names it.
    # @rbs header: String
    #: (String) -> String?
    def self.refused_type(header) = header[/\ACannot pass a value of type `([^`]+)` as an argument/, 1]

    # Whether a signature file is one that ships with RBS for Ruby itself.
    # @rbs path: String
    #: (String) -> bool
    def self.rubys?(path) = ROOTS.any? { File.expand_path(path).start_with?(_1) }

    # Whether every overload that the call can reach returns one type that no
    # argument makes. A question is left out: `date === nil` gives nil, where
    # its signature says bool.
    # @rbs overloads: Array[Overloads::Overload]
    # @rbs shapes: Array[Overloads::Call]
    #: (Array[Overloads::Overload], Array[Overloads::Call]) -> bool
    def self.settled?(overloads, shapes)
      reached = overloads.select { |overload| shapes.any? { Overloads.reachable?(overload, _1) } }
      !reached.empty? && reached.none? { _1.any || _1.returns == "bool" || _1.returns.start_with?(Overloads::GENERIC) } && shapes.all? { Overloads.agree?(overloads, _1) }
    end
  end
end
