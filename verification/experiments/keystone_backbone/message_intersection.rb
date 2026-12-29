# frozen_string_literal: true

require "rbs"
require_relative "dispatch"

class MessageIntersection
  CORE = { "nil" => "::NilClass", "true" => "::TrueClass", "false" => "::FalseClass" }.freeze

  def self.core
    @core ||= begin
      env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
      builder = RBS::DefinitionBuilder.new(env: env)
      env.class_decls.filter_map do |name, entry|
        next unless entry.is_a?(RBS::Environment::ClassEntry)
        [CORE.key(name.to_s) || name.to_s, builder.build_instance(name).methods.keys.map(&:to_s).to_set]
      end.to_h
    end
  end

  def initialize(source, scanner: Chain::Source.new)
    @scan = scanner.initialize_mode(%i[branch short_circuit receiver])
    @scan.scan(Prism.parse(source).value)
    @rows = @scan.build.rows
    @closed = @scan.graph.close
    @owners = @scan.defs.keys.reject { _1[1] }.group_by(&:last)
    @methods = Hash.new { |h, k| h[k] = Set.new }
    @owners.each { |name, keys| keys.each { |owner,| @methods[owner] << name } }
    @base = (@scan.defs.keys.map(&:first) + @rows.values.flatten.filter_map(&:literal) +
             %w[nil true false ::Integer ::String ::Symbol]).uniq
  end

  def sites
    fields = @scan.defs.flat_map do |key, bodies|
      next [] if key[1] || !bodies.one?
      ResponseRoute.nodes(bodies.first).filter_map do |node|
        @scan.field(key, node.name) if node.class.name.start_with?("Prism::InstanceVariable")
      end
    end
    { result: @rows.select { |_, edges| edges.any?(&:message) }.keys,
      field: (fields | @rows.keys | @scan.demands.keys).grep(/^v:/) }
  end

  def forward(id, domain, open_lookup)
    edges = @rows[id]
    return domain unless edges
    edges.flat_map do |edge|
      fixed = @closed[edge.source]&.type
      if edge.message
        return domain if !fixed && open_lookup
        choices = fixed ? [fixed] : @owners.fetch(edge.message, []).map(&:first)
        values = choices.map { |o| @closed["m:#{o}##{edge.message}"]&.type }
      else
        values = [edge.literal || fixed]
      end
      return domain if values.include?(nil)
      values.flat_map { |v| v == "bool" ? %w[true false] : [v] }
    end.uniq
  end

  def compare(id, wide: false, dynamic: false, unknown: false, open_lookup: false)
    domain = wide ? @base | self.class.core.keys : @base
    domain = domain + %i[other1 other2] if dynamic || unknown
    f = forward(id, domain, open_lookup)
    raise "unlisted return" unless (f - domain).empty?
    names = @scan.demands.fetch(id, Set.new)
    r = domain.select do |label|
      dynamic || label.is_a?(Symbol) || names.all? do |name|
        @methods[label].include?(name) || self.class.core[label]&.include?(name) ||
          self.class.core.fetch("::Object").include?(name)
      end
    end
    [f, r, f & r]
  end

  def measure(totals)
    sites.each do |group, ids|
      ids.each do |id|
        totals[[group, :requested]] += 1 if @scan.demands.key?(id)
        [false, true].each do |open|
          modes = [{}, { wide: true }, { wide: true, unknown: true }, { wide: true, dynamic: true }]
          trials = modes.map { |opts| compare(id, open_lookup: open, **opts) }
          trials.each_with_index do |(f, r, both), i|
            key = [group, open, i]
            if i.zero? && @scan.demands.key?(id)
              totals[key + [:demand_forward, f.size == @base.size ? :all : f.size]] += 1
              totals[key + [:boolean_not]] += 1 if f.sort == %w[false true] && @scan.demands[id] == Set["!"] && both == f
            end
            totals[key + [:demand_retained]] += 1 if trials[0][1].one? && trials[0][1] == r
            totals[key + [:from_wide]] += 1 if trials[1].last.one? && trials[1][0].size > 1 && trials[1].last == both
            [f, r, both].each_with_index do |labels, k|
              status = if labels.empty?
                         :empty
                       elsif labels.size > 1
                         :alternative
                       elsif k.zero? || (k == 2 && f.one?)
                         :forward
                       else
                         :extra
                       end
              totals[key + [k, status]] += 1
            end
            totals[key + [:joint]] += 1 if both.one? && f.size > 1 && r.size > 1
            next unless i.zero? && both.one? && f.size > 1
            totals[key + [:retained]] += 1 if trials[1].last == both
            totals[key + [:unknown]] += 1 if trials[2].last == both
          end
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  totals = Hash.new(0)
  ARGV.each { |root| MessageIntersection.new(Input.read(root)).measure(totals) }
  totals.each { |k, v| puts "#{k.join(' ')} #{v}" }
end
