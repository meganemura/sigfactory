# frozen_string_literal: true

require_relative "budget"

module Chain
  class Receivers < Combination
    attr_reader :sites

    def build
      @sites = []
      super
    end

    def edge(target, kind, key, expr, requires = [])
      prior = sites.size
      result = super
      return result unless prior == sites.size && expr.is_a?(Prism::CallNode) && graph.rows.fetch(target).last.stop == :receiver
      recv = expr.receiver
      slot = receiver_slot(recv, key)
      group = if slot
                { "m" => :result, "p" => :parameter, "v" => :field }.fetch(slot[0])
              elsif substitute?(recv)
                slot = [key, @values.fetch(recv).location.start_offset]
                :assignment
              else
                recv.type
              end
      root = recv
      depth = 0
      first_send = expr
      while root.is_a?(Prism::CallNode) && !receiver_slot(root, key) && !origin(root, key)
        depth += 1
        first_send = root
        root = root.receiver
      end
      source = receiver_slot(root, key)
      anchor = if source
                 :slot
               elsif substitute?(root)
                 :assignment
               elsif root.is_a?(Prism::CallNode)
                 root.receiver ? :qualified : :implicit
               else
                 root.type
               end
      if root.is_a?(Prism::CallNode) && !source
        # A syntactic family is not evidence for dispatch or equal values.
        receiver = root.receiver
        scope = if !receiver || receiver.is_a?(Prism::SelfNode)
                  [:self, key[0], key[1]]
                elsif receiver.is_a?(Prism::CallNode)
                  [:constructed, key[0], receiver.receiver.slice]
                else
                  [:constant, key[0], receiver.slice]
                end
        contract = [scope, root.name]
      end
      sites << [target, group, slot, expr.name, anchor, depth, contract, root, first_send, graph.rows.fetch(target).last]
      result
    end

    # Removing a family touching one target loses at most one benefit
    # and saves one charge. Enumerate only the remaining families.
    def optimum(shared)
      index = {}.compare_by_identity
      shared.each_with_index { |xs, i| xs.each { |site| index[site[9]] = 1 << i } }
      masks = shared.flatten(1).map(&:first).uniq.filter_map do |target|
        edges = graph.rows.fetch(target).select(&:stop)
        next unless edges.all? { index.key?(_1) }
        edges.reduce(0) { |mask, edge| mask | index.fetch(edge) }
      end
      plans = (0...(1 << shared.size)).map do |choice|
        cost = choice.digits(2).sum
        released = masks.count { |mask| (mask & choice) == mask }
        [released - cost, -cost, choice]
      end
      saved, _, choice = plans.max
      selected = shared.each_with_index.filter_map { |xs, i| xs if choice[i] == 1 }
      [selected, saved]
    end

    # Charge one unknown per scoped, argument-free root. Give every
    # continuation for free, even if it would require a separate proof.
    def implicit_budget(uses, problem)
      implicit = uses.select { _1[4] == :implicit }
      plain = implicit.reject { _1[7].arguments || _1[7].block }
      families = plain.group_by { _1[6] }.values
      shared = families.select { |xs| xs.map(&:first).uniq.size > 1 }
      multiple = shared.select { |xs| xs.map { _1[8].name }.uniq.size > 1 }
      selected, saved = optimum(shared)
      plans = [families, shared, multiple, selected].map do |sets|
        projected = Minimum.new(graph)
        changes = {}.compare_by_identity
        sets.each_with_index do |xs, i|
          projected.inputs[i] = []
          projected.forced << i
          xs.each { |site| changes[site[9]] = i }
        end
        sets.flatten(1).map(&:first).uniq.each do |target|
          edges = graph.rows.fetch(target)
          projected.inputs.fetch(target).concat(edges.filter_map { changes[_1] }.uniq)
          projected.forced.delete(target) unless edges.any? { _1.stop && !changes.key?(_1) }
        end
        bound = projected.bounds
        raise "Inexact projection" unless bound[:lower] == bound[:upper]
        { families: sets.size, uses: sets.sum(&:size), released: problem.forced.size + sets.size - projected.forced.size,
          saved: problem.bounds[:lower] - bound[:upper] }
      end
      raise "Cycle penalty" unless plans.last[:saved] == saved
      { optimal: plans.last, excluded: implicit.size - plain.size, all: plans[0], shared: plans[1], distinct: plans[2] }
    end

    def profile(reference)
      problem = Minimum.new(graph)
      decisions = problem.bounds[:decisions].filter_map do |id|
        status, type = reference[id]
        [id, type] if status == :typed && Graph.exact?(type)
      end.to_h
      answers = graph.close(decisions)
      remaining = problem.inputs.keys - answers.keys
      expected = remaining.select { graph.barriers(_1, answers).include?(:receiver) }
      uses = sites.select { expected.include?(_1.first) }
      raise "Missing site" unless uses.size == expected.sum { |id| graph.rows[id].count { _1.stop == :receiver } }
      groups = uses.select { _1[2] }.group_by { _1[2] }
      report = groups.values.group_by { _1.first[1] }.transform_values do |sets|
        multi = sets.select { |xs| xs.map { _1[3] }.uniq.size > 1 }
        { groups: sets.size, known: sets.count { answers.key?(_1.first[2]) },
          distinct_messages: multi.size, distinct_targets: sets.count { |xs| xs.map(&:first).uniq.size > 1 },
          multi_targets: multi.flatten(1).map(&:first).uniq.size }
      end
      calls = uses.select { _1[1] == :call_node }
      contracts = calls.select { _1[6] }.group_by { _1[4] }.transform_values do |xs|
        sets = xs.group_by { _1[6] }.values
        shared = sets.select { |ys| ys.map(&:first).uniq.size > 1 }
        { groups: sets.size, shared: shared.size, targets: shared.flatten(1).map(&:first).uniq.size,
          max: sets.map { |ys| ys.map(&:first).uniq.size }.max }
      end
      paths = calls.map { _1[4] }.tally
      depths = calls.map { _1[5] }.tally
      { implicit: implicit_budget(uses, problem), contracts: contracts, paths: paths, depths: depths, targets: expected.size, uses: uses.size, shapes: uses.map { _1[1] }.tally, grouped: report }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Receivers.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  p scan.profile(inventory(ARGV.last))
end
