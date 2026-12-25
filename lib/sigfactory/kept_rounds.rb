# frozen_string_literal: true
# rbs_inline: enabled

require_relative "cache_file"
require_relative "new_lines"
require_relative "parameters"
require_relative "results"

module Sigfactory
  # Where the rounds of body inference stood when a whole run settled, kept
  # so that a quick run after a small change starts from there and not from
  # nothing. The types in it may hold each other up once the code below them
  # changed, so only a run that writes no signature starts from it
  # (Workspace#rounds). It reads and writes one file of the cache, and knows
  # nothing of the checker or the app.
  module KeptRounds
    # The decisions as the last round left them, before the rules after the
    # rounds; the types that bodies of libraries gave (Reading); the defs
    # typed as a tuple or a record; and the names that raise on nil, with
    # those that may not (NilCalls).
    State = Data.define(
      :decisions, #: Results::Decisions
      :bodied, #: Array[NewLines::Written]
      :tuples, #: Hash[[String, String, bool], [Integer, String]]
      :records, #: Hash[[String, String, bool], Array[Symbol]]
      :raising, #: Set[String]
      :taken, #: Set[String]
      :files #: Array[String] -- the changed files, whose places a quick run answers for; none in what is kept
    )

    # @rbs path: String
    # @rbs state: State
    #: (String, State) -> void
    def self.write(path, state)
      found = state.decisions
      CacheFile.write(path, {
        methods: found.methods.map(&:to_h), variables: found.variables.map(&:to_h), parameters: found.parameters.map(&:to_h), library: found.library.map(&:to_h), blocks: found.blocks.map(&:to_h),
        bodied: state.bodied.map(&:to_h), tuples: state.tuples.to_a, records: state.records.to_a, raising: state.raising.to_a, taken: state.taken.to_a
      })
    end

    # What the file holds, or nil where it holds nothing that can be used.
    # @rbs path: String
    #: (String) -> State?
    def self.read(path)
      found = CacheFile.read(path) or return nil
      rows = lambda do |name, type|
        found.fetch(name).map do |row|
          fields = row.transform_keys(&:to_sym) #: Hash[Symbol, untyped]
          type.new(**fields)
        end
      end #: ^(String, untyped) -> Array[untyped]
      decisions = Results::Decisions.new(
        methods: rows.call("methods", Results::Decision), variables: rows.call("variables", Results::Variable), parameters: rows.call("parameters", Parameters::Decision),
        interfaces: [], blocks: rows.call("blocks", Results::Block), answers: [], library: rows.call("library", Results::Decision), read: []
      )
      State.new(decisions:, bodied: rows.call("bodied", NewLines::Written), tuples: found.fetch("tuples").to_h, records: found.fetch("records").to_h { |place, keys| [place, keys.map(&:to_sym)] },
                raising: found.fetch("raising").to_set, taken: found.fetch("taken").to_set, files: [])
    rescue KeyError, ArgumentError, NoMethodError, TypeError
      # Another version of sigfactory wrote it.
      nil
    end
  end
end
