# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"
require_relative "../diagnosis"
require_relative "../results"
require_relative "../test_helper_self"

module Sigfactory
  # The refusals of a nil that a test may pass, where sigfactory itself left
  # that nil out of the parameter's type (NilStops):
  #
  #     setup { @user = User.first }
  #     test("sends") { Digest.new.perform(@user) }
  #
  # A type that the rounds decide is the union of what every call passes, the
  # calls of the tests too. So where it lacks the nil of a test, the method
  # raises on nil anyway, and the test would say so itself. A preview of a mail
  # is run by hand and says nothing.
  #
  # The checker says which method each call reaches, since another method of
  # the same name may take the same type and read the nil: a line about that
  # one stays, and so does one about a call whose method is not known.
  #
  # It is pure: what the checker says of a text and the decided types in, the
  # refusals to leave out out. It knows Prism and nothing of Steep or files.
  module LentNils
    PASSED = /\ACannot pass a value of type `(.+)` as an argument of type `(.+)`/ #: Regexp

    # The class methods that hand what they take to an instance's. `new` is
    # none here: NilStops leaves no nil out of what `initialize` takes.
    RUNS = { "perform_later" => "perform", "perform_now" => "perform" }.freeze #: Hash[String, String]

    # The arms of the decided types, by the method, as `::Digest#perform`.
    # @rbs decided: Array[Parameters::Decision]
    #: (Array[Parameters::Decision]) -> Hash[String, Set[Set[String]]]
    def self.types(decided)
      found = {} #: Hash[String, Set[Set[String]]]
      decided.each do |row|
        type = row.type or next
        own = row.method.delete_prefix("self.")
        (found["#{row.owner}#{own == row.method ? "#" : "."}#{own}"] ||= Set.new) << Results.arms(type).to_set
      end
      found
    end

    # The refusals of such a nil, with the text they were said of.
    # @rbs rows: Array[Diagnostic] -- of one file
    # @rbs types: Hash[String, Set[Set[String]]] -- as types gives them
    # @rbs reached: ^() -> Hash[[Integer, Integer, String], Array[String]] -- the methods that the calls of a name reach which start at a place, "" for one the checker does not know
    # @rbs &text: () -> String
    #: (Array[Diagnostic], Hash[String, Set[Set[String]]], ^() -> Hash[[Integer, Integer, String], Array[String]]) { () -> String } -> Array[Diagnostic]
    def self.lent(rows, types, reached, &text)
      asked = rows.to_h { [_1, without_nil(_1)] }.compact
      return [] if asked.empty? || types.empty?

      calls = passed(text.call)
      methods = reached.call
      asked.filter_map do |row, arms|
        names = (calls[[row.line, row.column]] || []).flat_map { methods.fetch(_1, [""]) }
        row if !names.empty? && names.all? { types[def_of(_1)]&.include?(arms) }
      end
    end

    # The def that takes what a call of the method passes.
    # @rbs name: String -- as `::Digest.perform_later`
    #: (String) -> String
    def self.def_of(name)
      owner, _, own = name.rpartition(".")
      RUNS.key?(own) && !owner.empty? ? "#{owner}##{RUNS.fetch(own)}" : name
    end
    private_class_method :def_of

    # What the parameter takes, where the value is refused for its nil alone.
    # @rbs row: Diagnostic
    #: (Diagnostic) -> Set[String]?
    def self.without_nil(row)
      return if !TestHelperSelf.test?(row.path) || row.path.include?("/previews/") || !(said = PASSED.match(row.message))

      asked = Results.arms(said[2].to_s).to_set
      asked if Results.arms(said[1].to_s).to_set - asked == Set["nil"]
    end
    private_class_method :without_nil

    # The calls that the value at each place is passed to, each by where it
    # starts and its name.
    # @rbs text: String
    #: (String) -> Hash[[Integer, Integer], Array[[Integer, Integer, String]]]
    def self.passed(text)
      found = {} #: Hash[[Integer, Integer], Array[[Integer, Integer, String]]]
      waiting = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode)

        (node.arguments&.arguments || []).flat_map { _1.is_a?(Prism::KeywordHashNode) ? _1.elements.flat_map { |one| [one, *one.compact_child_nodes] } : [_1] }.each do |value|
          (found[[value.location.start_line, value.location.start_character_column]] ||= []) << [node.location.start_line, node.location.start_character_column, node.name.to_s]
        end
      end
      found
    end
    private_class_method :passed
  end
end
