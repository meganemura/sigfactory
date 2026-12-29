# frozen_string_literal: true

require_relative "locals"
require_relative "results"
require_relative "consumers"
require_relative "preserve"

module Chain
  class Combination < Locals
    RULES = %i[local assignment preserve conversion predicate join].freeze

    def build
      @shape = Consumers.new
      super
    end

    def substitute?(expr) = @enabled.include?(:local) && super

    def edge(target, kind, key, expr, requires = [])
      if expr.is_a?(Prism::CallNode) && expr.receiver && !expr.safe_navigation?
        args = expr.arguments&.arguments || []
        if @enabled.include?(:assignment) && expr.attribute_write? && !expr.block && !args.empty? &&
           args.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) }
          return edge(target, kind, key, args.last, requires + [:assignment_result])
        end
        if @enabled.include?(:preserve) && Preserve::IDENTITY.include?(expr.name) && !expr.arguments
          block = expr.block
          ordinary = if %i[each tap].include?(expr.name)
                       block.is_a?(Prism::BlockNode) && ResponseRoute.nodes(block).none? { _1.is_a?(Prism::BreakNode) }
                     else
                       !block
                     end
          return edge(target, kind, key, expr.receiver,
                      requires + [:"returns_receiver_#{expr.name}", :ordinary_block_exit]) if ordinary
        end
        if @enabled.include?(:join) && @shape.operation(expr) == :join && (gate = @shape.gate(expr.receiver))
          needs = requires + [:join_string, :"#{gate}_array", :lexical_self]
          needs << :ordinary_block_exit if gate == :map
          return graph.add(target, kind, literal: "::String", requires: needs)
        end
        if !expr.arguments && !expr.block && !origin(expr, key)
          type = Results::CONVERT[expr.name] if @enabled.include?(:conversion)
          type ||= Results::BOOLEAN[expr.name] if @enabled.include?(:predicate)
          if type
            return graph.add(target, kind, literal: type,
                             requires: requires + [:lexical_self, :result_coverage, :"normal_#{expr.name}"])
          end
        end
      end
      super
    end

    def self.trial(defs, choice)
      scan = new.initialize_mode([:branch, :short_circuit] + choice)
      scan.defs.merge!(defs)
      scan.build
    end

    def self.analyze(tree, reference)
      scan = Source.new.initialize_mode([:branch, :short_circuit])
      scan.scan(tree)
      original = scan.build
      base = original.close
      graph = trial(scan.defs, RULES)
      full = graph.close
      raise "Changed base" unless base.all? { |id, a| full[id] == a }
      fresh = full.except(*base.keys)
      minimal = fresh.to_h { |id, _| [id, []] }
      scores = {}
      (0..RULES.size).each do |n|
        RULES.combination(n) do |choice|
          table = trial(scan.defs, choice).close
          raise "Missing base" unless base.all? { |id, a| table[id] == a }
          raise "Unstable type" unless table.all? { |id, a| full[id]&.type == a.type }
          scores[choice] = table.size - base.size
          fresh.each_key do |id|
            next unless table.key?(id)
            minimal[id] << choice if minimal[id].none? { |prior| (prior - choice).empty? }
          end
        end
      end
      checks = fresh.map do |id, answer|
        status, type = reference[id]
        next :unchecked unless status == :typed && Graph.exact?(type)
        next :narrower_boolean if type == "bool" && %w[true false].include?(answer.type)
        type == answer.type ? :agree : :different
      end
      joint = minimal.select { |_, sets| sets.all? { _1.size > 1 } }.keys
      categories = lambda do |ids|
        ids.map { |id| reference.dig(id, 0) || :absent }.tally
      end
      sources = joint.flat_map { |id| graph.rows.fetch(id).filter_map(&:source) }
      details = { statuses: categories.call(fresh.keys), joint_statuses: categories.call(joint),
                  immediate_sources: sources.uniq.size, multiplicity: sources.tally.values.tally,
                  depths: joint.map { |id| fresh[id].depth }.tally }
      { details: details, base: base.size, gained: fresh.size, supports: minimal.values.tally, checks: checks.tally,
        frontier: scores.group_by { |k, _| k.size }.transform_values { _1.map(&:last).max },
        joint: joint.map { fresh[_1].requires.to_a.sort }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  p Chain::Combination.analyze(Prism.parse(Input.read(ARGV.first)).value, inventory(ARGV.last))
end
