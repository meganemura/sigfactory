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
      reached = reaching(target, calls.group_by(&:name))
      @witness = {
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

Sigfactory::Parameters.singleton_class.prepend ConstructorWitness
path = ARGV.fetch(0)
abort "choose a fresh trace path" if File.exist?(path)
exit_code = Sigfactory::CLI.new.run(["rbs"])
exit exit_code unless exit_code.zero?
File.write(path, JSON.pretty_generate(Sigfactory::Parameters.witness || abort("no new-shape evidence")))
