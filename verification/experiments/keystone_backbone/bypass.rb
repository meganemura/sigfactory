# frozen_string_literal: true

require_relative "call_tables"

class Bypass < CallTables
  def opaque_paths(node, env)
    labels = @allowed || @domain
    return labels.map { [_1, env] } unless @group
    key = [:opaque, @group.call(node)]
    return [[env.fetch(key), env]] if env.key?(key)
    labels.map { [_1, env.merge(key => _1)] }
  end

  def split_outputs(group)
    @group = group
    types
  ensure
    @group = nil
  end

  def restricted(site, allowed)
    @allowed = allowed
    project(site, {})
  ensure
    @allowed = nil
  end

  def profile(site)
    independent = project(site, {})
    singles = @domain.map { |value| restricted(site, [value]) }
    common = singles.flatten.uniq
    raise unless (common - independent).empty?
    status = if common.empty?
               :empty
             elsif common.size == 1
               :fixed
             elsif singles.any? { _1.size > 1 }
               :within
             else
               :across
             end
    [status, singles, independent - common]
  end

  def pair_union(site)
    @domain.combination(2).flat_map { |pair| restricted(site, pair) }.uniq
  end

  def self.measure(source, counts)
    scanner = Arguments.new
    scanner.scan(Prism.parse(source).value)
    scanner.defs.each do |key, bodies|
      next unless bodies.one? && key.last != "initialize"
      body = bodies.first
      next unless ResponseRoute.nodes(body).any? { |n| n.is_a?(Prism::AndNode) || n.is_a?(Prism::OrNode) }
      stress = new(body)
      next unless stress.eligible?
      stress.classify
      next unless stress.reused
      sites = stress.calls.keys
      { stress: stress, free: new(body, :free) }.each do |mode, model|
        model.classify
        whole = model.profile(nil)
        counts[[mode, :whole_shared, whole.first]] += 1
        if whole.first == :fixed
          labels = whole[1].flatten.uniq
          { syntax: :type.to_proc, text: :slice.to_proc }.each do |group, fn|
            split = model.split_outputs(fn)
            counts[[mode, group, split&.size]] += 1
          end
          counts[[mode, :whole_type, labels.first]] += 1
          wider = new(body, mode, DOMAIN + ["::Fresh"]).profile(nil)
          counts[[mode, :whole_survives]] += 1 if wider[1].flatten.uniq == labels
        end
        raise unless model.pair_union(nil).sort == model.types.sort
        sites.each do |site|
          independent = model.project(site, {})
          next unless independent.size > 1
          counts[[mode, :unvisited]] += 1 unless model.calls.key?(site)
          status, singles, missing = model.profile(site)
          counts[[mode, status]] += 1
          if status == :fixed
            wide = new(body, mode, DOMAIN + ["::Fresh"])
            wider_status, values, = wide.profile(site)
            counts[[mode, :fixed_reached]] += 1 if model.calls.key?(site)
            counts[[mode, :survives]] += 1 if wider_status == :fixed && values.flatten.uniq == singles.flatten.uniq
            counts[[mode, :whole, whole.first]] += 1
            counts[[mode, :type, singles.flatten.first]] += 1
          end
          counts[[mode, :lost_labels]] += missing.size
          counts[[mode, :always]] += 1 if singles.all? { _1.size > 1 }
          singles.each { |types| counts[[mode, :pinned, [2, types.size].min]] += 1 }
          raise unless model.pair_union(site).sort == independent.sort
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| Bypass.measure(Input.read(root), counts) }
  p counts
end
