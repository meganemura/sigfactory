# frozen_string_literal: true

# Compare conditional graph answers to a separate reference inventory.
# A match is agreement with a signature, never a semantic proof.
require_relative "source"
require_relative "../input"
require_relative "../transitions"
require_relative "../measure"

module Chain
  class Trial
    attr_reader :graph, :reference, :base

    def initialize(graph, inventory)
      @graph = graph
      @reference = inventory.filter_map do |id, (status, type, _)|
        [id, graph.seed(id, type)] if graph.rows.key?(id) && status == :typed && Graph.exact?(type)
      end.to_h
      @base = graph.close
    end

    def hide
      reference.to_h do |id, expected|
        rest = reference.except(id)
        prediction = graph.answer(id, rest)
        reasons = if !prediction
                    graph.barriers(id, rest)
                  elsif prediction.type == expected.type
                    [:agree]
                  elsif expected.type == "bool" && %w[true false].include?(prediction.type)
                    [:narrower_boolean]
                  else
                    [:different]
                  end
        [id, [reasons, prediction, expected.type]]
      end
    end

    def give
      reference.reject { |k, _| base.key?(k) }.to_h do |id, answer|
        expanded = graph.close({ id => answer.type }, base: base)
        effects = expanded.select { |key, v| key != id && v.decisions.include?(id) }
        [id, effects]
      end
    end

    def ablate
      groups = Hash.new { |h, reason| h[reason] = [] }
      graph.rows.each_key do |id|
        next if base.key?(id)
        graph.barriers(id, base).each { |reason| groups[reason] << id }
      end
      groups.sort_by { |_, keys| -keys.size }.to_h do |reason, keys|
        # Supply only independently specified reference answers at the
        # barrier. Never infer a type merely because an edge is removed.
        decisions = reference.slice(*keys).transform_values(&:type)
        expanded = graph.close(decisions, base: base)
        induced = expanded.keys - base.keys - decisions.keys
        [reason, [keys.size, decisions.size, induced]]
      end
    end
  end

  def self.rejected(source, graph)
    tr = Protocols.new(hypotheses: [])
    tr.enabled = %w[bool str int]
    plan = IvarChecker.new.build_result_plan(tr.translate(source), hypotheses: [], translator: tr)
    proven = solve(plan, true, tr.body_names.values.reduce(Set.new, :|)).first
    plan.fetch("queries").filter_map do |query|
      pair = query.values_at("klass", "method")
      next if proven.key?(pair)
      key = "m:::#{pair.first}##{pair.last}"
      edges = graph.rows[key]
      reason = if edges.nil?
                 :no_lexical_match
               elsif edges.size != 1
                 :multiple_bodies
               else
                 edge = edges.first
                 edge.stop || (edge.literal ? :source_atom : { "m" => :result, "p" => :argument, "v" => :field }.fetch(edge.source[0]))
               end
      [key, reason]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project, output = ARGV
  src = Input.read(root)
  scan = Chain::Source.new
  scan.scan(Prism.parse(src).value)
  graph = scan.build
  run = Chain::Trial.new(graph, inventory(project))
  hidden = run.hide
  given = run.give
  ablation = run.ablate
  rejected = Chain.rejected(src, graph)
  p nodes: graph.rows.keys.map { _1[0] }.tally, unknown: scan.unknown.map(&:first).tally,
    base: run.base.size, reference: run.reference.size
  p rejected: rejected.size, why: rejected.map(&:last).tally
  p hidden: hidden.values.flat_map(&:first).tally
  %i[branch short_circuit receiver].each do |mode|
    alternative = Chain::Source.new.initialize_mode([mode])
    alternative.scan(Prism.parse(src).value)
    scenario = Chain::Trial.new(alternative.build, inventory(project))
    extended = scenario.base
    raise "Lost original" unless (run.base.keys - extended.keys).empty?
    p enabled: mode, new_answers: (extended.keys - run.base.keys).size, total_induced: scenario.give.values.sum(&:size), hidden: scenario.hide.values.count { |v| v.first == [:agree] }
  end
  sizes = given.values.map(&:size).sort
  p given: sizes.tally, mean: sizes.sum.fdiv([sizes.size, 1].max).round(4),
    depth: given.values.flat_map(&:values).map(&:depth).max
  p ablation: ablation.transform_values { |n, seeds, induced| [n, seeds, induced.size] }
  data = { edges: graph.rows.transform_values { _1.map(&:to_h) }, unknown: scan.unknown,
           locations: scan.locations, rejected: rejected, hidden: hidden, given: given,
           ablation: ablation, base: run.base }
  File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) { _1.puts JSON.generate(data) }
end
