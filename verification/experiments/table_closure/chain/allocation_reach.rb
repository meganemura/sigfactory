# frozen_string_literal: true

require_relative "allocation"
require_relative "query_audit"

module Chain
  class AllocationReach < Source
    attr_reader :hits

    def initialize(modules, mode)
      super()
      @modules = modules
      @mode = mode
      @hits = Hash.new { |h, k| h[k] = Set.new }
      initialize_mode([:branch, :short_circuit])
    end

    def enabled_allocation?(_expr) = true

    def edge(target, kind, key, expr, requires = [])
      return super unless expr.is_a?(Prism::CallNode) && %i[new create create!].include?(expr.name)
      return super unless enabled_allocation?(expr)
      return super unless expr.receiver.is_a?(Prism::ConstantReadNode) || expr.receiver.is_a?(Prism::ConstantPathNode)
      name = expr.receiver.slice.delete_prefix("::")
      return super unless Allocation.kind(name, @modules) == :opaque_over_inherited
      return super unless Graph.exact?("::#{name}") && !expr.block && !expr.safe_navigation?
      assumptions = %i[constant_identity ordinary_new lexical_self]
      unless expr.name == :new
        return super if @mode == :new
        owner = Relation.new(@modules).lookup(@modules.dig(name, "itself"), expr.name.to_s)
        return super unless owner == "ActiveRecord::Persistence::ClassMethods"
        args = expr.arguments&.arguments || []
        scalar = args.empty? || (args.one? && [Prism::HashNode, Prism::KeywordHashNode].any? { args.first.is_a?(_1) })
        return super unless scalar || (args.one? && !%i[array_node splat_node forwarding_arguments_node].include?(args.first.type))
        return super unless scalar || @mode == :assume_scalar
        assumptions << :standard_creation
        assumptions << :scalar_attributes unless scalar
      end
      hits[expr.location.start_offset] << target
      graph.add(target, kind, literal: "::#{name}", requires: requires + assumptions)
    end

    def self.measure(tree, modules, reference)
      baseline = Source.new.initialize_mode([:branch, :short_circuit])
      baseline.scan(tree)
      original = baseline.build.close
      %i[new literal assume_scalar].to_h do |mode|
        scan = new(modules, mode)
        scan.scan(tree)
        table = scan.build.close
        raise "Changed answer" unless original.all? { |id, prior| table[id]&.type == prior.type }
        extra = table.except(*original.keys)
        targets = scan.hits.values.flat_map(&:to_a).uniq
        [mode, { sites: scan.hits.size, targets: targets.map { _1[0] }.tally,
                 extra: extra.keys.map { _1[0] }.tally, downstream: (extra.keys - targets).size,
                 checks: extra.map { |id, answer| QueryAudit.compare([answer.type.delete_prefix("::")], reference[id]) }.tally }]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p Chain::AllocationReach.measure(Prism.parse(Input.read(root)).value, modules, inventory(project))
  end
end
