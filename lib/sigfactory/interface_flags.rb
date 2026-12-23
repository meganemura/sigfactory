# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "needs"

module Sigfactory
  # The parameters whose needs hang on another parameter of the method, the
  # flag, as the title does on detail in `book.title if detail`. It is pure:
  # the def, its rows, and what the bodies ask by the truth of a flag in, the
  # rows with a Given for each truth out. It knows Prism and nothing of the
  # checker, files, or Rails.
  #
  # Neither checker follows a flag into the type of another parameter, so
  # what it says is written as overloads: one for a flag that is false or
  # nil, one for true, and one for any other value, which asks for both,
  # since such a call does not show which way the body goes.
  module InterfaceFlags
    TRUTHS = { "false" => false, "true" => true }.freeze #: Hash[String, bool]

    # The rows of one method, with the flag that says the most, or as they
    # were where none says more. silent holds a row for each parameter that
    # not every way through the body asks for something. A parameter with an
    # interface of its own is no flag, since its type is taken. The block
    # gives what the bodies ask of the first place, and what they take beside
    # it, with the second one so; nil where one of them may read it in
    # another way.
    # @rbs definition: Prism::DefNode
    # @rbs rows: Array[Interfaces::Row]
    # @rbs silent: Array[Interfaces::Row]
    # @rbs &given: (Needs::place, Needs::place, bool) -> [Hash[String, bool], Array[String]]?
    # @rbs hangs: ^(Interfaces::Row) -> bool -- whether a flag may say more of the parameter
    #: (Prism::DefNode, Array[Interfaces::Row], Array[Interfaces::Row], ?hangs: ^(Interfaces::Row) -> bool) { (Needs::place, Needs::place, bool) -> [Hash[String, bool], Array[String]]? } -> [Array[Interfaces::Row], Array[Interfaces::Row]]
    def self.told(definition, rows, silent, hangs: ->(_) { true }, &given)
      names = Needs.places(definition)
      best = (names.keys - rows.map(&:place)).filter_map do |flag|
        omitted = omitted(definition, names.fetch(flag)) or next
        found = (rows + silent).select { _1.place != flag && hangs.call(_1) }.filter_map { with(_1, flag, names.fetch(flag).to_s, omitted, &given) }
        found unless found.empty?
      end.max_by(&:size) || [] #: Array[Interfaces::Row]
      told = best.map(&:place)
      [rows.reject { told.include?(_1.place) } + best, silent.reject { told.include?(_1.place) }]
    end

    # The row with what each truth of the flag asks, nil where that is no
    # more than every way does.
    # @rbs row: Interfaces::Row
    # @rbs flag: Needs::place
    # @rbs name: String
    # @rbs omitted: String
    # @rbs &given: (Needs::place, Needs::place, bool) -> [Hash[String, bool], Array[String]]?
    #: (Interfaces::Row, Needs::place, String, String) { (Needs::place, Needs::place, bool) -> [Hash[String, bool], Array[String]]? } -> Interfaces::Row?
    def self.with(row, flag, name, omitted, &given)
      found = TRUTHS.transform_values { |truth| given.call(row.place, flag, truth) || (return nil) }
      asks = found.transform_values { |asked, _| asked.keys.sort }
      return nil if found.all? { |truth, (_, passes)| asks[truth] == row.decision.asks && passes == row.decision.passes }

      cases = found.map { |truth, (_, passes)| Interfaces::Given.new(flag: name, truth:, omitted: truth == omitted, asks: asks.fetch(truth), passes:) }
      # Where one truth takes any value, only the other one asks.
      asked = asks.values.reject { _1.include?(Interfaces::TOP) }.flatten.uniq.sort
      return nil if asked.empty?

      decision = row.decision.with(asks: asked, passes: cases.map(&:passes).reduce(:&) || [], body: Interfaces::BODIES.fetch(-1), given: cases, reason: nil)
      row.with(decision:, first: [], flag:, cases: found.transform_values { |asked, _| asked.select { |_, first| first }.keys }, always: (row unless row.decision.asks.empty?))
    end

    # The truth of the parameter in a call that leaves it out: "false" or
    # "true" by a literal default, "" where the default does not say, and
    # "never" where a call has to pass it. nil for a parameter that is no
    # flag: an overload may have to require it, which cannot be written
    # behind another optional one.
    # @rbs definition: Prism::DefNode
    # @rbs name: Symbol
    #: (Prism::DefNode, Symbol) -> String?
    def self.omitted(definition, name)
      parameters = definition.parameters or return nil
      optional = parameters.optionals.find { _1.is_a?(Prism::OptionalParameterNode) && _1.name == name }
      return nil if optional && !optional.equal?(parameters.optionals.first)

      optional ||= parameters.keywords.find { _1.is_a?(Prism::OptionalKeywordParameterNode) && _1.name == name }
      case optional
      when nil then "never"
      when Prism::OptionalParameterNode, Prism::OptionalKeywordParameterNode then truth(optional.value) || ""
      end
    end

    # The truth of a literal, nil for anything else.
    # @rbs node: Prism::node?
    #: (Prism::node?) -> String?
    def self.truth(node)
      case node
      when Prism::FalseNode, Prism::NilNode then "false"
      when Prism::TrueNode, Prism::IntegerNode, Prism::StringNode, Prism::SymbolNode then "true"
      end
    end
  end
end
