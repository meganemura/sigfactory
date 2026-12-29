# frozen_string_literal: true

require_relative "inner_contracts"

module Chain
  class JointReadiness < Placement
    def initialize(primary, secondary)
      super()
      raise "Overlapping targets" unless (primary.keys & secondary.keys).empty?
      ways.merge!(primary).merge!(secondary)
      @secondary = secondary.keys.to_set
      @scope = ways.to_h { |id, paths| [id, paths.reduce(Set[id], :|)] }
    end

    def product(a, b)
      result = []
      a.each_with_index do |x, i|
        b.each_with_index do |y, j|
          state = x.combine(y)
          result[i+j] = result[i+j] ? result[i+j].tie(state) : state
        end
      end
      result
    end

    def leaf(primary, secondary, selected)
      n = score(secondary, selected)
      RangeScore.new(score(primary, selected), n, n)
    end

    # Condition on a shared decision and split the remaining scopes.
    # Keep target identities in the scopes to exclude manual choices.
    def solve(keys, rows, chosen = Set.new)
      if keys.size <= 7
        secondary, primary = rows.partition { |id, _| @secondary.include?(id) }.map(&:to_h)
        return (0..keys.size).map do |k|
          keys.combination(k).map do |xs|
            selected = chosen | xs
            leaf(primary, secondary, selected)
          end.reduce(:tie)
        end
      end
      free = keys.to_set
      groups = []
      frequency = Hash.new(0)
      rows.each_key do |id|
        scope = @scope.fetch(id) & free
        scope.each { frequency[_1] += 1 }
        linked, groups = groups.partition { |set, _| scope.empty? ? set.empty? : set.intersect?(scope) }
        ids = [id]
        linked.each { |set, members| scope.merge(set); ids.concat(members) }
        groups << [scope, ids]
      end
      if groups.size > 1
        return groups.map { |set, ids| solve(set.to_a, rows.slice(*ids), chosen) }.reduce { |a,b| product(a,b) }
      end
      key = frequency.max_by(&:last).first
      rest = keys - [key]
      no = solve(rest, rows, chosen)
      yes = solve(rest, rows, chosen | [key])
      [no.first] + (1...no.size).map { |i| no[i].tie(yes[i-1]) } + [yes.last]
    end

    def ranges
      dp = components.map { |keys, rows| solve(keys, rows) }.reduce { |a,b| product(a,b) }
      best = dp.first
      dp.map do |s|
        best = s if s.gain > best.gain
        best
      end
    end

    def self.report(runs)
      receivers, = ReceiverBudget.plan(runs)
      primary = Placement.new
      runs.each_with_index do |(g, m, ids, extra, _), i|
        primary.add(i, g, m, ids, writers: false, literals: true, additional: extra)
      end
      joint = new(primary.ways, receivers.ways)
      states = joint.ranges
      exact, _, picks = primary.curves
      exact.each_with_index do |value, k|
        raise "Primary mismatch" unless states[k].gain == value
        cost = exact.index(value)
        raise "Wrong cost" unless picks[k].size == cost
        n = receivers.score(receivers.ways, picks[k].to_set)
        raise "Witness outside range at #{k}, cost #{cost}: #{n} vs #{states[k].inspect}" unless (states[k].low..states[k].high).cover?(n)
        next unless [1, 2, 10, 42, 100, 247, 393, exact.size - 1].include?(k)
        p budget: k, followers: value, ready: [states[k].low, states[k].high], witness: n
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::JointReadiness.report(ARGV.each_slice(2).map { Chain::InnerContracts.extract(*_1) })
end
