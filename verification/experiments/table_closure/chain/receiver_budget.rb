# frozen_string_literal: true

require_relative "placement"

module Chain
  class ReceiverBudget < ExternalInputs
    attr_reader :receivers

    def build
      @receivers = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if expr.is_a?(Prism::CallNode)
        graph.rows.fetch(target).drop(first).each do |e|
          next unless e.stop == :receiver && !@receivers.key?(e)
          recv = expr.receiver
          recv = @values.fetch(recv) if substitute?(recv)
          @receivers[e] = receiver_request(recv, key, expr.name.to_s)
        end
      end
      result
    end

    def receiver_request(recv, key, name)
      [receiver_slot(recv, key), name, recv&.type]
    end

    def self.extract(root, project)
      load(root, project) do |ext, modules, *run|
        g, missing, ids, extra = expand(*run)
        demands = {}
        (ids - missing).grep_v(/^m:.*#initialize$/).each do |id|
          edges = g.rows.fetch(id)
          next unless edges.filter_map(&:stop).uniq == [:receiver]
          demands[id] = edges.select { _1.stop }.map { ext.receivers.fetch(_1) }
        end
        ext.connect(g, extra, demands, modules)
        return yield(ext, g, missing, ids, extra, demands) if block_given?
        [g, missing, ids, extra, demands]
      end
    end

    def connect(_graph, _extra, _demands, _modules)
    end

    def self.plan(runs)
      f = Placement.new
      counts = Hash.new(0)
      runs.each_with_index do |(g, missing, ids, extra, demands), i|
        choices = (ids - missing).grep_v(/^m:.*#initialize$/).to_set | extra
        proofs = Supports.solve(g, choices, literals: true)
        demands.each do |id, requests|
          inputs = requests.map(&:first).uniq
          if inputs.include?(nil)
            counts[:unmapped] += 1
            next
          end
          ways = inputs.reduce([Set.new]) do |sets, slot|
            Supports.minimal(sets.product(proofs.fetch(slot, [])).map { |a, b| a | b })
          end.reject { _1.include?(id) }
          if ways.empty?
            counts[:blocked] += 1
          elsif ways.any?(&:empty?)
            counts[:baseline] += 1
          else
            counts[:review] += 1
            f.ways[[i, id]] = ways.map { |set| set.map { |x| [i, x] }.to_set }
          end
        end
      end
      [f, counts]
    end
  end
end

module Chain
  class ReceiverBudget
    def self.ready(runs, selection)
      runs.each_with_index.flat_map do |(g, _, _, _, demands), i|
        seeds = selection.filter_map { |j, id| id if i == j }
        known = Replay.evaluate(g, seeds)
        demands.filter_map do |id, calls|
          [i, id] if !seeds.include?(id) && calls.all? { |slot,| known.key?(slot) }
        end
      end.to_set
    end

    def self.report(runs, refs)
      f, counts = plan(runs)
      base = ready(runs, [])
      raise "Wrong baseline" unless base.size == counts[:baseline]
      mask = f.ways.keys.select { |i, id| refs.fetch(i).dig(id, 0) == :untyped }.to_set
      states = f.span(mask)
      exact, greedy, picks = f.curves
      p categories: counts, untyped: mask.size, components: f.components.map { _1.first.size }.tally
      picks.each_with_index do |chosen, k|
        selected = chosen.to_set
        reached = ready(runs, chosen) - base
        expected = f.ways.filter_map do |id, paths|
          id if !selected.include?(id) && paths.any? { _1.subset?(selected) }
        end.to_set
        raise "Receiver replay mismatch" unless expected == reached && reached.size == exact[k]
        next unless [1, 2, 3, 10, 42, 100, exact.size - 1].include?(k)
        p budget: k, ready: exact[k], greedy: greedy[k] || greedy.last,
          untyped: [states[k].low, states[k].high], choices: chosen.map { _1.last[0] }.tally
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::ReceiverBudget.extract(*_1) }
  refs = ARGV.each_slice(2).map { |_, project| inventory(project) }
  Chain::ReceiverBudget.report(runs, refs)
end
