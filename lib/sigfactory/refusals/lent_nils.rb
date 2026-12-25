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
  # It is pure: what the checker says of a text and the decided types in, the
  # refusals to leave out out. It knows Prism and nothing of Steep or files.
  module LentNils
    PASSED = /\ACannot pass a value of type `(.+)` as an argument of type `(.+)`/ #: Regexp

    # The methods that the checker names by another name than the def.
    RUNS = { "new" => "initialize", "perform_later" => "perform", "perform_now" => "perform" }.freeze #: Hash[String, String]

    # The arms of the decided types, by the name of the method.
    # @rbs decided: Array[Parameters::Decision]
    #: (Array[Parameters::Decision]) -> Hash[String, Set[Set[String]]]
    def self.types(decided)
      found = {} #: Hash[String, Set[Set[String]]]
      decided.each do |row|
        type = row.type or next
        (found[row.method.delete_prefix("self.")] ||= Set.new) << Results.arms(type).to_set
      end
      found
    end

    # The refusals of such a nil, with the text they were said of.
    # @rbs rows: Array[Diagnostic] -- of one file
    # @rbs types: Hash[String, Set[Set[String]]] -- as types gives them
    # @rbs &text: () -> String
    #: (Array[Diagnostic], Hash[String, Set[Set[String]]]) { () -> String } -> Array[Diagnostic]
    def self.lent(rows, types, &text)
      asked = rows.to_h { [_1, without_nil(_1)] }.compact
      return [] if asked.empty? || types.empty?

      methods = passed(text.call)
      asked.filter_map do |row, arms|
        row if methods[[row.line, row.column]]&.any? { |name| [name, RUNS[name]].compact.any? { types[_1]&.include?(arms) } }
      end
    end

    # What the parameter takes, where the value is refused for its nil alone.
    # @rbs row: Diagnostic
    #: (Diagnostic) -> Set[String]?
    def self.without_nil(row)
      return if !TestHelperSelf.test?(row.path) || row.path.include?("/previews/") || !(said = PASSED.match(row.message))

      asked = Results.arms(said[2].to_s).to_set
      asked if Results.arms(said[1].to_s).to_set - asked == Set["nil"]
    end
    private_class_method :without_nil

    # The names of the methods that the value at each place is passed to.
    # @rbs text: String
    #: (String) -> Hash[[Integer, Integer], Array[String]]
    def self.passed(text)
      found = {} #: Hash[[Integer, Integer], Array[String]]
      waiting = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode)

        (node.arguments&.arguments || []).flat_map { _1.is_a?(Prism::KeywordHashNode) ? _1.elements.flat_map { |one| [one, *one.compact_child_nodes] } : [_1] }.each do |value|
          (found[[value.location.start_line, value.location.start_character_column]] ||= []) << node.name.to_s
        end
      end
      found
    end
    private_class_method :passed
  end
end
