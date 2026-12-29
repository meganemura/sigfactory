# frozen_string_literal: true

require_relative "read_sites"

class CallTables < ReadSites
  attr_reader :calls

  def initialize(body, mode = :stress, domain = DOMAIN)
    super
    @calls = {}.compare_by_identity
  end

  def paths(node, env, share)
    if node.is_a?(Prism::CallNode)
      simple = node.receiver && !node.safe_navigation? && !node.arguments && !node.block && !node.attribute_write?
      @calls[node] = simple ? :receiver : :opaque
      if node.equal?(@site)
        inputs = simple ? paths(node.receiver, env, share) : [[:any, env]]
        return inputs.flat_map do |value, state|
          @table.fetch(value, []).map { [_1, state] }
        end
      end
    end
    super
  end

  def project(site, table, share: true)
    @site = site
    @table = table
    types(share: share)
  ensure
    @site = nil
  end

  # A path consults this syntactic site at most once. A table is safe
  # exactly when every row is safe and all bypass paths are safe.
  def candidates(site, kind = calls.fetch(site))
    bypass = project(site, {})
    return [:bypass, {}] if bypass.size > 1
    inputs = kind == :receiver ? @domain : [:any]
    rows = inputs.to_h do |x|
      [x, @domain.to_h { |y| [y, project(site, { x => [y] })] }]
    end
    targets = bypass.empty? ? (@domain - %w[true false]) | ["bool"] : bypass
    solutions = {}
    targets.each do |type|
      table = rows.transform_values do |effects|
        effects.select { |_, labels| (labels - [type]).empty? }.keys
      end
      next if table.values.any?(&:empty?)
      raise unless project(site, table) == [type]
      local = project(site, table, share: false)
      solutions[type] = [local.size == 1 ? :forward : :extra, table]
    end
    [solutions.empty? ? :row_conflict : :possible, solutions]
  end

  def self.measure(source, counts)
    scanner = Arguments.new
    scanner.scan(Prism.parse(source).value)
    scanner.defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      body = bodies.first
      next unless ResponseRoute.nodes(body).any? { |n| n.is_a?(Prism::AndNode) || n.is_a?(Prism::OrNode) }
      model = new(body)
      next unless model.eligible?
      base = model.classify
      next unless model.reused
      counts[[:base, base.first]] += 1
      free = new(body, :free)
      free.classify
      relaxed = []
      outcomes = []
      model.calls.dup.each do |site, kind|
        free_reason, other = free.candidates(site, kind)
        counts[[:relaxed, free_reason]] += 1
        relaxed.concat(other.values.map(&:first))
        reason, solutions = model.candidates(site)
        counts[[kind, reason]] += 1
        solutions.each do |type, (label, table)|
          outcomes << label
          counts[[:table, label]] += 1
          constants = table.values.reduce(:&)
          counts[[:constant, label]] += 1 unless constants.empty?
          next unless label == :extra
          counts[[:type, type]] += 1
          counts[[:rows, table.values.map(&:size).sort]] += 1
          constant_extra = constants.any? do |v|
            model.project(site, table.transform_values { [v] }, share: false).size > 1
          end
          counts[[:constant_replay, constant_extra]] += 1
          counts[:free_others] += 1 if free.project(site, table) == [type]
          wider = new(body, :stress, DOMAIN + ["::Fresh"])
          wider.classify
          _, expanded = wider.candidates(site)
          if expanded.key?(type)
            status, larger = expanded.fetch(type)
            counts[[:extended, status]] += 1 if table.all? { |x, ys| (ys - larger.fetch(x)).empty? }
          end
          counts[:all_rows] += 1 if model.project(site, table.transform_values { DOMAIN }).size > 1

        end
      end
      { method: outcomes, relaxed_method: relaxed }.each do |scope, labels|
        best = labels.include?(:extra) ? :extra : labels.empty? ? :none : :forward
        counts[[scope, best]] += 1
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| CallTables.measure(Input.read(root), counts) }
  p counts
end
