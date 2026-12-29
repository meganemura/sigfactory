# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../results"

module Sigfactory
  # The types that stand on a method which keeps a value under a condition
  # (MemoEnds.conditional?), without their nil: `@customer` below among them.
  #
  #     @customer = current_customer
  #
  # The written type holds that nil, and `sigfactory check` reads the types
  # without it (CLI#beyond_conditions). It is not followed from place to
  # place: the rounds that give such a method no type say which rows stand on
  # one, since they decide those otherwise. A row they decide alike keeps its
  # type whole. A row that stands on one may hold a nil of its own too, which
  # goes with the other, so the caller also asks what the check says under the
  # decisions of those rounds.
  #
  # It is pure: two sets of decisions in, the changed one out. It knows
  # nothing of the checker, files, or Rails.
  module ConditionalNils
    # A refusal of a value with a nil for its place.
    MISFIT = /\A(?:Cannot|The method cannot) .*\bnil\b/ #: Regexp

    # The decisions with no nil in the type of each row that the others decide
    # otherwise.
    # @rbs decisions: Results::Decisions
    # @rbs without: Results::Decisions -- the same with no type for such a method
    #: (Results::Decisions, Results::Decisions) -> Results::Decisions
    def self.told(decisions, without)
      methods = without.methods.to_h { [[_1.owner, _1.name, _1.singleton], _1.type] }
      variables = without.variables.to_h { [[_1.owner, _1.name], _1.type] }
      parameters = without.parameters.to_h { [[_1.owner, _1.method, _1.parameter], _1.type] }
      blocks = without.blocks.to_h { [[_1.owner, _1.name, _1.singleton], _1.types] }
      decisions.with(
        methods: decisions.methods.map { |row| (type = row.type) && methods[[row.owner, row.name, row.singleton]] != type ? row.with(type: bare(type)) : row },
        variables: decisions.variables.map { |row| (type = row.type) && variables[[row.owner, row.name]] != type ? row.with(type: bare(type)) : row },
        parameters: decisions.parameters.map { |row| (type = row.type) && parameters[[row.owner, row.method, row.parameter]] != type ? row.with(type: bare(type)) : row },
        blocks: decisions.blocks.map { |row| blocks[[row.owner, row.name, row.singleton]] == row.types ? row : row.with(types: row.types.map { bare(_1) }) }
      )
    end

    # The type with no nil beside another type in it, at any depth.
    # @rbs type: String
    #: (String) -> String
    def self.bare(type)
      return type if type == "nil"

      type.gsub(/ \| nil\b/, "").gsub(/\bnil \| /, "").gsub(/(?<=[\w\])}])\?(?=[\s,\])}]|\z)/, "")
    end
  end
end
