# frozen_string_literal: true

require_relative "priorities"

module Chain
  class Remainder
    def self.reason(id, edges, missing)
      return [:bridge] if missing.include?(id)
      stops = edges.filter_map(&:stop).uniq.sort
      return stops unless stops.empty?
      return [:dispatch_target] if edges.any?(&:message)
      return [:self_cycle] if edges.any? { _1.source == id }
      [:upstream]
    end

    def self.audit(runs, refs, all: false)
      frontier = Priorities.load(runs)
      totals = Hash.new(0)
      groups = Hash.new { |h, k| h[k] = Hash.new(0) }
      kinds = Hash.new(0)
      runs.each_with_index do |run, i|
        g, missing, ids, = ExternalInputs.expand(*run)
        base = Replay.evaluate(g, [])
        ids.grep_v(/^m:.*#initialize$/).each do |id|
          next unless all || refs.fetch(i).dig(id, 0) == :untyped
          if base.key?(id) && !missing.include?(id)
            totals[:base] += 1
          elsif frontier.ways.key?([i, id])
            totals[:followers] += 1
          else
            reason = reason(id, g.rows.fetch(id), missing)
            totals[:remaining] += 1
            groups[reason][id[0]] += 1
            kinds[id[0]] += 1
          end
        end
      end
      [totals, kinds, groups]
    end

    # Relax each chosen category completely. This only removes recorded
    # stops. It does not supply any new type or establish completeness.
    def self.envelope(groups, audit)
      names = groups.keys.flatten.uniq.sort
      bits = names.each_with_index.to_h { |name, i| [name, 1 << i] }
      rows = groups.map do |stops, counts|
        [stops.sum { bits.fetch(_1) }, counts.values.sum, audit.fetch(stops, {}).values.sum]
      end
      (0..names.size).map do |k|
        best = -1
        winners = []
        names.combination(k) do |choice|
          mask = choice.sum { bits.fetch(_1) }
          total = untyped = 0
          rows.each do |need, n, marked|
            next unless (need & mask) == need
            total += n
            untyped += marked
          end
          next if total < best
          winners.clear if total > best
          best = total
          winners << [choice, untyped]
        end
        [best, winners.map(&:first).reduce(:&), winners.map(&:last).minmax]
      end
    end

    def self.report(runs, refs)
      totals, kinds, groups = audit(runs, refs)
      all, _, full = audit(runs, refs, all: true)
      p all: all
      envelope(full, groups).each_with_index do |(n, required, range), k|
        p categories: k, optimistic: n, required: required, untyped: range
      end
      p totals: totals, remaining: kinds
      groups.sort_by { |_, counts| -counts.values.sum }.each do |stops, counts|
        p stops: stops, total: counts.values.sum, kinds: counts
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::ExternalInputs.load(*_1) }
  refs = ARGV.each_slice(2).map { |_, project| inventory(project) }
  Chain::Remainder.report(runs, refs)
end
