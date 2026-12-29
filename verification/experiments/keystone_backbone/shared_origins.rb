# frozen_string_literal: true

require_relative "branch_ranking"

class SharedOrigins < BranchRanking
  class Trace < FieldOrigins::Substituted
    def origins = @origins ||= {}.compare_by_identity

    def edge(target, kind, key, expr, requires = [])
      start = graph.rows.fetch(target, []).size
      super.tap do
        graph.rows.fetch(target).drop(start).each { |e| origins[e] ||= expr }
      end
    end
  end

  def initialize(source)
    super
    trace = Trace.new.initialize_mode(%i[branch short_circuit receiver])
    trace.scan(Prism.parse(source).value)
    rows = trace.build.rows
    raise unless rows == @rows
    @origin = {}.compare_by_identity
    rows.each do |id, edges|
      edges.each_with_index { |e, i| @origin[@rows[id][i]] = trace.origins[e] }
    end
  end

  def selected?(kind, id, edges)
    return super unless kind == :restricted
    edges.any? { |e| @keep.include?(e) }
  end

  def measure(c)
    audit(c)
    f = models(:none, wide: true)
    both = models(:shared, wide: true)
    gains = @ids.select { |id| both[id].one? && f[id].size > 1 }
    groups = Hash.new { |h, k| h[k] = [] }
    @rows.each do |id, edges|
      edges.each do |e|
        next if e.message || !@shared.include?(e.source)
        node = @origin.fetch(e)
        raise unless node
        token = e.source.start_with?("p:") ? e.source : node.location.start_offset
        groups[[e.source, token]] << [id, e]
      end
    end
    buckets = Hash.new { |h, k| h[k] = [] }
    groups.each do |(source, _), pairs|
      kind = if pairs.map(&:first).uniq.size >= 2
               source.start_with?("p:") ? :parameter : :expression
             elsif source.start_with?("m:")
               :call
             else
               :field
             end
      c[[:groups, kind]] += 1
      buckets[kind].concat(pairs.map(&:last))
    end
    buckets[:reuse] = buckets[:parameter] + buckets[:expression]
    covered = Set.new
    buckets.each do |kind, edges|
      @keep = {}.compare_by_identity
      edges.each { |e| @keep[e] = true }
      trial = models(:restricted, wide: true)
      kept = gains.select { |id| trial[id] == both[id] }
      covered.merge(kept) if %i[call field].include?(kind)
      if kind == :reuse
        alone = models(:restricted, wide: true, forward: false)
        [alone, trial].each_with_index do |t, i|
          @ids.each { |id| c[[:reuse, i, [2, t.fetch(id).size].min]] += 1 }
        end
      end
      c[[:retained, kind]] += gains.count { |id| trial[id] == both[id] }
      c[[:rows, kind]] += @rows.count { |id, row| selected?(:restricted, id, row) }
    end
    c[:covered] += covered.size
    groups.each do |(source, _), pairs|
      next if source.start_with?("p:") || pairs.map(&:first).uniq.size < 2
      c[:substitution] += 1 if pairs.any? { |_, e| e.requires.include?(:binding_identity) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| SharedOrigins.new(Input.read(root)).measure(counts) }
  p counts
end
