# frozen_string_literal: true

require_relative "concern_routes"

module Chain
  class PathFinder < ConcernRoutes
    def self.model(call, modules)
      node = call.receiver
      return :indirect unless node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
      name = node.slice.delete_prefix("::")
      return :unknown unless Graph.exact?("::#{name}") && modules.dig(name, "objects")&.include?("ActiveRecord::Base")
      chain = modules.dig(name, "itself") || []
      lookup = Relation.new(modules)
      core = "ActiveRecord::Core::ClassMethods"
      return :override unless chain.include?(core) && lookup.lookup(chain, "find") == core
      return :fallback unless lookup.lookup(chain.drop(chain.index(core) + 1), "find") == "ActiveRecord::Querying"
      relation = modules.dig("#{name}::ActiveRecord_Relation", "objects")
      return :relation unless lookup.lookup(relation, "find") == "ActiveRecord::FinderMethods"
      "::#{name}"
    end

    def self.evidence(pair, arg, registrations, paths, modules)
      return :fallback if arg.is_a?(Prism::OrNode)
      key = arg.arguments.arguments.first.unescaped
      entries = registrations[pair]
      return :multiple if entries.size > 1
      actions = entries.empty? ? [pair.last] : entries.first.last
      contexts = ConcernRoutes.check(modules, paths, pair, actions, key)
      return :unseen if contexts.empty?
      contexts.all? { _1.first == :supported } ? :supported : :gap
    end

    def measure_finders(tree, routes, modules, reference)
      paths = NestedRoutes.index(routes)
      QueryPath.members(routes).each_key { |pair| paths[pair] << ["id"] }
      registrations = QueryCallback.registrations(tree)
      rows = []
      sites = {}
      defs.each do |key, bodies|
        next if key[1] || !bodies.one?
        ResponseRoute.nodes(bodies.first).grep(Prism::InstanceVariableWriteNode).each do |write|
          call = write.value
          next unless QueryCardinality.shape(call) == :parameter
          path = PathFinder.evidence([key.first, key.last], call.arguments.arguments.first, registrations, paths, modules)
          model = PathFinder.model(call, modules)
          rows << [path, model.is_a?(String) ? :model : model]
          next unless path == :supported && model.is_a?(String) && !call.safe_navigation?
          id = field(key, write.name)
          (sites[id] ||= Set.new) << model
          yield id, model, write if block_given?
        end
      end
      { sites: rows.tally, target_checks: sites.map { |id, tags| QueryAudit.compare(tags.map { _1.delete_prefix("::") }, reference[id]) }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    scan = Chain::PathFinder.new
    tree = Prism.parse(Input.read(root)).value
    scan.scan(tree)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p scan.measure_finders(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value, modules, inventory(project))
  end
end
