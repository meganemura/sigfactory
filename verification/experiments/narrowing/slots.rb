# frozen_string_literal: true

# Read a completed run without booting the project. Keep the positions the
# command counts, including ones that have no entry in the decision cache.
require "json"
require "sigfactory"
require "sigfactory/type_breakdown"

class Census < Sigfactory::TypeBreakdown
  def initialize(files)
    super
    @names = Hash.new { |h, k| h[k] = Hash.new { |m, s| m[s] = Set.new } }
    files.each_value do |text|
      Sigfactory::Outline.of(text, hooks: Sigfactory::Workspace::HOOKS).each do |ns|
        ns.defined_methods.each do |m|
          key = ns.name.delete_prefix("::") + (m.singleton ? "." : "#") + m.name
          params = m.parameters.reject { %w[block nokey].include?(_1.kind) }
          parameter_keys(params).to_a.zip(params) { |slot, param| @names[key][slot] << param.name }
        end
      end
    end
  end

  def rows(signatures)
    methods = Hash.new { |h, k| h[k] = [] }
    variables = {}
    returns, needing, hints = Set.new, Set.new, Set.new
    signatures.each do |text|
      declarations = RBS::Parser.parse_signature(text).last
      Sigfactory::Stats.collect_typed(declarations, [], returns, needing, hints)
      collect(declarations, "", methods, variables)
    end
    output = []
    @methods.each do |key, shapes|
      functions = methods[key]
      output << ["methods", key, nil, (returns.include?(key) || needing.include?(key)) ? functions.map { _1.return_type.to_s }.uniq.sort : nil]
      mappings = functions.map { parameter_types(_1) }
      positions = slots(key, shapes, mappings)
      aligned = shapes.one? && !mappings.empty? && mappings.all? { _1.keys.to_set == positions }
      positions.each do |position|
        names = @names[key][position]
        name = names.one? && names.first ? names.first : position.join("-")
        types = mappings.map { _1[position] }
        output << ["parameters", key, name, aligned && types.all? { concrete?(_1) } ? types.map(&:to_s).uniq.sort : nil]
      end
    end
    @variables.each do |owner, name|
      type = variables[[owner, name]]
      output << ["variables", owner, name.to_s, type && concrete?(type) ? [type.to_s] : nil]
    end
    output
  end
end

Dir.chdir(ARGV.fetch(0, ".")) do
  data = JSON.parse(File.read(".sigfactory/results.json"))
  reasons = {}
  %w[methods parameters variables].each do |kind|
    data.fetch(kind).each do |r|
      key = r.fetch("owner").delete_prefix("::")
      if kind == "methods"
        key += (r["singleton"] ? "." : "#") + r["name"]
      elsif kind == "parameters"
        key += r["method"].start_with?("self.") ? "." + r["method"].delete_prefix("self.") : "#" + r["method"]
      end
      reasons[[kind, key, kind == "variables" ? r["name"] : r["parameter"]]] = r["reason"]
    end
  end
  patterns = JSON.parse(File.read(".sigfactory/facts.json")).fetch("inputs").fetch("patterns")
  paths = Sigfactory::TypeBreakdown.folders(patterns).flat_map { Dir["#{_1}/**/*.rb"] }
  files = paths.to_h { [_1, Sigfactory::Inputs.text(_1)] }.select { |_, t| Sigfactory::Trees.of(t).success? }
  census = Census.new(files)
  signatures = Dir["sig/**/*.rbs"].sort.map { Sigfactory::Inputs.text(_1) }
  report = Sigfactory::TypeBreakdown.to_h(census.measure(signatures))
  warn JSON.generate(report)
  rows = census.rows(signatures)
  abort "slot count mismatch" unless rows.size == report["total"] && rows.count { !_1.last } == report["untyped"]
  abort "duplicate slot" unless rows.map { _1.first(3) }.uniq.size == rows.size
  puts JSON.generate(rows.map { |r| r + [r.last ? nil : reasons[r.first(3)]] })
end
