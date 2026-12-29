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
      while root.is_a?(Prism::CallNode) && !receiver_slot(root, key) && !origin(root, key)
        depth += 1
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
      sites << [target, group, slot, expr.name, anchor, depth, contract]
      result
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
      { contracts: contracts, paths: paths, depths: depths, targets: expected.size, uses: uses.size, shapes: uses.map { _1[1] }.tally, grouped: report }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Receivers.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.build
  p scan.profile(inventory(ARGV.last))
end
