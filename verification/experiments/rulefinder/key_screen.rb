# frozen_string_literal: true

require_relative "argument_paths"

class KeyScreen < ArgumentPaths
  def initialize
    super
    @models = Set.new
    @custom = Set.new
  end

  def visit(n, owner = nil, method = nil)
    if n.is_a?(Prism::ClassNode) && !owner
      name = n.constant_path.slice
      @models << name if %w[ApplicationRecord ActiveRecord::Base].include?(n.superclass&.slice)
      walk(n) do |q|
        @custom << name if q.is_a?(Prism::CallNode) && %i[primary_key= table_name=].include?(q.name)
      end
    end
    super
  end

  def key_hint(receiver, schema)
    return :dynamic unless receiver.is_a?(Prism::ConstantReadNode)
    name = receiver.slice
    return :unknown_model unless @models.include?(name) && !@custom.include?(name)
    table = name.gsub(/([a-z])([A-Z])/, '\1_\2').downcase + "s"
    lines = schema.lines.grep(/^\s*create_table "#{Regexp.escape(table)}",/)
    return :unknown_schema unless lines.one?
    line = lines.first
    return :unknown_key if line.match?(/primary_key:|id: false|\*\*/) || !line.match?(/ do \|\w+\|\s*$/)
    :conventional
  end

  def evidence(id, schema)
    key = [:[], :find, 0]
    return unless %i[assignment_result statement].include?(classify(id, key))
    outer = id.first == :r ? @rhs.fetch(id) : single.fetch(id).first
    return unless matches?(outer, key)
    inner = resolve(args(outer).first)
    source = inner.receiver
    raw = source.is_a?(Prism::CallNode) && source.name == :params && !source.receiver &&
      args(source).empty? && args(inner).one? && args(inner).first.is_a?(Prism::SymbolNode)
    [key_hint(outer.receiver, schema), raw ? :raw_lookup : :other]
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new(0)
  rank_slots(ARGV, graph_class: KeyScreen) do |graph, pool, unknown, app|
    sha = git("rev-parse", "HEAD:verification/targets/#{app}").strip
    schema = git("-C", File.join(ARGV.first, app), "show", "#{sha}:db/schema.rb")
    (graph.nested[[:[], :find, 0]] & pool).each do |id|
      next if id.first == :p
      result = graph.evidence(id, schema)
      totals[[!!unknown, id.first, *result]] += 1 if result
    end
  end
  p totals
end
