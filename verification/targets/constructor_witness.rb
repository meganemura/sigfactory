# frozen_string_literal: true

# Run instead of sigfactory rbs in a fresh CodeTriage copy. Inspect the
# final round that produced both parameter decisions, not an earlier round.
require "sigfactory"
require "json"

module ConstructorWitness
  OWNER = "::GitBranchnameGenerator"

  def decide(methods, calls, names, **options)
    @sites = []
    rows = super
    target = methods.find { |m| m.owner == OWNER && m.name == "initialize" }
    if target && options[:new_shape]
      joins = calls.select { _1.name == "join" }.map(&:to_h)
      reached = reaching(target, calls.group_by(&:name))
      @witness = {
        joins: joins,
        open: target.open, parameters: target.parameters.map { [_1.kind, _1.name] },
        filtered: @sites, reached: reached.map { |c| [c.path, c.line, c.arguments.size, c.keywords, c.spread] },
        decisions: rows.select { _1.owner == OWNER && _1.method == "initialize" }.map(&:to_h)
      }
    end
    rows
  end

  def takes?(method, call)
    accepted = super
    if method.owner == OWNER && method.name == "initialize"
      @sites << [call.path, call.line, call.arguments.size, call.keywords.keys, call.spread, accepted]
    end
    accepted
  end

  attr_reader :witness
end

# Observe the comparison that actually terminates Workspace#settle.
module ConstructorRounds
  attr_reader :constructor_rounds

  def settled?(before, after)
    equal = super
    parameters = [before, after].map do |round|
      round.parameters.select { _1.owner == ConstructorWitness::OWNER && _1.method == "initialize" }.map(&:to_h)
    end
    methods = [before, after].map { |round| round.methods.select(&:type).map(&:to_h) }
    @constructor_rounds = { equal:, parameters:, methods: }
    equal
  end
end

Sigfactory::Results.singleton_class.prepend ConstructorRounds
Sigfactory::Parameters.singleton_class.prepend ConstructorWitness

path = ARGV.fetch(0)
abort "choose a fresh trace path" if File.exist?(path)
exit_code = Sigfactory::CLI.new.run(["rbs"])
exit exit_code unless exit_code.zero?
trace = Sigfactory::Parameters.witness || abort("no new-shape evidence")
rounds = Sigfactory::Results.constructor_rounds || abort("no settlement evidence")
File.write(path, JSON.pretty_generate(trace.merge(rounds: rounds)))
