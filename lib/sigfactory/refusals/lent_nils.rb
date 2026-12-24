# frozen_string_literal: true
# rbs_inline: enabled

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
  # It is pure: what the checker says and the decided types in, the refusals
  # to leave out out.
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

    # @rbs row: Diagnostic
    # @rbs call: (Call | Read)?
    # @rbs types: Hash[String, Set[Set[String]]] -- as types gives them
    #: (Diagnostic, (Call | Read)?, Hash[String, Set[Set[String]]]) -> bool
    def self.lent?(row, call, types)
      return false unless call.is_a?(Call) && TestHelperSelf.test?(row.path) && !row.path.include?("/previews/") && (passed = PASSED.match(row.message))

      given = Results.arms(passed[1].to_s).to_set
      asked = Results.arms(passed[2].to_s).to_set
      given - asked == Set["nil"] && [call.method, RUNS[call.method]].compact.any? { types[_1]&.include?(asked) || false }
    end
  end
end
