# frozen_string_literal: true

require_relative "allocation_joint"

module Chain
  class ScopeJoint < AllocationJoint
    def self.filter?(node)
      return false unless node.is_a?(Prism::LambdaNode) && !node.parameters
      return false unless node.body.is_a?(Prism::StatementsNode) && node.body.body.one?
      call = node.body.body.first
      return false unless call.is_a?(Prism::CallNode) && call.name == :where && !call.receiver && !call.block
      args = call.arguments&.arguments
      args&.one? && args.first.is_a?(Prism::KeywordHashNode) &&
        args.first.elements.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
    end

    def self.scope_kind(tree, producer, modules)
      return unless producer.is_a?(Prism::CallNode) && !producer.block && !producer.arguments && !producer.safe_navigation?
      return unless producer.receiver.is_a?(Prism::ConstantReadNode)
      name = producer.receiver.slice
      return unless modules.dig(name, "objects")&.include?("ActiveRecord::Base")
      rel = modules.dig("#{name}::ActiveRecord_Relation", "objects")
      lookup = Relation.new(modules)
      return unless lookup.lookup(rel, "find") == "ActiveRecord::FinderMethods"
      method = producer.name.to_s
      classify_scope(tree, name, method, modules, lookup, rel)
    end

    def self.classify_scope(tree, name, method, modules, lookup, rel)
      kind, = FieldLookup.first(modules, [name, true, method])
      return :custom if kind == :app
      source = modules.dig(name, "own", method)
      return unless kind == :gem && source.is_a?(Array) && source[0].end_with?("/active_record/scoping/named.rb") &&
                    source[2] == method && lookup.lookup(modules.dig(name, "itself"), method) == name &&
                    lookup.lookup(rel, "where") == "ActiveRecord::QueryMethods"
      calls = tree.statements.body.grep(Prism::ClassNode).select do |n|
        n.constant_path.slice == name && n.body.is_a?(Prism::StatementsNode)
      end.flat_map { _1.body.body }.grep(Prism::CallNode).select do |n|
        first = n.arguments&.arguments&.first
        n.name == :scope && !n.receiver && first.is_a?(Prism::SymbolNode) && first.unescaped == method
      end
      return :named unless calls.one? && !calls.first.block && calls.first.arguments.arguments.size == 2 &&
                           filter?(calls.first.arguments.arguments.last)
      :filter
    end

    def edge(target, kind, key, expr, requires = [])
      assumption = expr && @scope_assumptions&.[](expr.location.start_offset)
      requires = requires + %i[association_model filter_dispatch union_dispatch distinct_dispatch] if assumption == :composed_preserves_model
      super(target, kind, key, expr, assumption ? requires + [assumption] : requires)
    end

    attr_writer :scope_assumptions

    def self.trial(tree, routes, modules, reference)
      finder = PathFinder.new
      finder.scan(tree)
      paths = {}
      finder.measure_finders(tree, routes, modules, {}) { |_, tag, w| paths[w.value.location.start_offset] = tag }
      index = NestedRoutes.index(routes)
      QueryPath.members(routes).each_key { |pair| index[pair] << ["id"] }
      registrations = QueryCallback.registrations(tree)
      candidates = Hash.new { |h, k| h[k] = {} }
      finder.defs.each do |key, bodies|
        next if key[1] || !bodies.one?
        ResponseRoute.nodes(bodies.first).grep(Prism::InstanceVariableWriteNode).each do |write|
          call = write.value
          next unless QueryCardinality.shape(call) == :parameter && !call.safe_navigation?
          kind = scope_kind(tree, call.receiver, modules)
          next unless kind
          next unless PathFinder.evidence([key.first, key.last], call.arguments.arguments.first, registrations, index, modules) == :supported
          candidates[kind][call.location.start_offset] = "::#{call.receiver.receiver.slice}"
        end
      end
      baseline = nil
      assumptions = {}
      [nil, :filter, :named, :composed, :custom].map do |kind|
        paths.merge!(candidates[kind]) if kind
        candidates[kind].each_key { assumptions[_1] = :"#{kind}_preserves_model" } if kind
        scan = new(modules, RULES, paths)
        scan.scope_assumptions = assumptions
        scan.scan(tree)
        table = scan.build.close
        extra = baseline ? table.except(*baseline.keys) : {}
        baseline = table
        next unless kind
        raise "Missing scope assumption" unless extra.values.all? { _1.requires.include?(:"#{kind}_preserves_model") }
        [kind, candidates[kind].size, extra.keys.map { _1[0] }.tally,
         extra.map { |id, ans| QueryAudit.compare([ans.type.delete_prefix("::")], reference[id]) }.tally]
      end.compact
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    tree = Prism.parse(Input.read(root)).value
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p Chain::ScopeJoint.trial(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value, modules, inventory(project))
  end
end
