# frozen_string_literal: true

require_relative "allocation_reach"

module Chain
  class AllocationJoint < AllocationReach
    RULES = %i[new creation path].freeze

    def initialize(modules, rules, paths)
      super(modules, :assume_scalar)
      @rules = rules
      @paths = paths
    end

    def enabled_allocation?(expr) = @rules.include?(expr.name == :new ? :new : :creation)

    def edge(target, kind, key, expr, requires = [])
      if expr.is_a?(Prism::CallNode)
        tag = @paths[expr.location.start_offset]
        if @rules.include?(:path) && tag && expr.name == :find
          return graph.add(target, kind, literal: tag, requires: requires + %i[scalar_path finder_dispatch lexical_self])
        end
      end
      super
    end

    def self.minima(tables, id)
      successful = tables.keys.select { |rules| tables.fetch(rules).key?(id) }
      successful.reject { |rules| successful.any? { |other| other.size < rules.size && (other - rules).empty? } }
    end

    def self.joint(tree, routes, modules, reference)
      finder = PathFinder.new
      finder.scan(tree)
      paths = {}
      finder.measure_finders(tree, routes, modules, {}) do |_, tag, write|
        paths[write.value.location.start_offset] = tag
      end
      targets = []
      tables = (0..RULES.size).flat_map { RULES.combination(_1).to_a }.to_h do |rules|
        scan = new(modules, rules, paths)
        scan.scan(tree)
        table = scan.build.close
        targets = scan.hits.values.flat_map(&:to_a).uniq.grep(/^v:/) if rules == [:new]
        [rules, table]
      end
      full = tables.fetch(RULES)
      tables.each_value do |table|
        raise "Non-monotone trial" unless table.all? { |id, ans| full[id]&.type == ans.type }
      end
      open = targets - tables.fetch([:new]).keys
      combined = full.keys.select { |id| minima(tables, id).all? { _1.size > 1 } }
      { pending: open.size, solved: open.select { full.key?(_1) }.map { minima(tables, _1) }.tally,
        combined: combined.map { _1[0] }.tally,
        checks: combined.map { |id| QueryAudit.compare([full[id].type.delete_prefix("::")], reference[id]) }.tally,
        assumptions: combined.map { |id| full[id].requires.include?(:scalar_attributes) }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    tree = Prism.parse(Input.read(root)).value
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p Chain::AllocationJoint.joint(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value, modules, inventory(project))
  end
end
