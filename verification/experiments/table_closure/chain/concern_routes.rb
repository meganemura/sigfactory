# frozen_string_literal: true

require_relative "nested_routes"

module Chain
  class ConcernRoutes < NestedRoutes
    def self.check(modules, paths, pair, actions, key)
      owner, method = pair
      modules.filter_map do |klass, info|
        next unless info["class"] && info["objects"]&.include?(owner.delete_prefix("::"))
        kind, target, = FieldLookup.first(modules, [klass, false, method])
        next [:dispatch, 0] unless kind == :app && target == [owner, false, method]
        selected = paths.select do |(controller, action), _|
          controller == "::#{klass}" && (actions == :all || (actions.is_a?(Array) && actions.include?(action)))
        end
        next [:no_route, 0] if selected.empty?
        next [:missing_key, 0] unless selected.values.flatten(1).all? { _1.include?(key) }
        count = selected.keys.count { |_, action| FieldLookup.first(modules, [klass, false, action]).first == :app }
        [count == selected.size ? :supported : :action_gap, count, selected.size]
      end
    end

    def concerns(tree, routes, modules)
      paths = NestedRoutes.index(routes)
      groups = []
      callbacks(tree, routes) do |pair, shape, mode, actions, arg|
        next unless mode == :included && shape != :fallback
        groups << ConcernRoutes.check(modules, paths, pair, actions, arg.arguments.arguments.first.unescaped)
      end
      rows = groups.flatten(1)
      { sites: groups.size, contexts: rows.map(&:first).tally, pairs: rows.sum { _1[2] || 0 }, resolved: rows.sum { _1[1] },
        supported: groups.count { |g| !g.empty? && g.all? { _1.first == :supported } } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    scan = Chain::ConcernRoutes.new
    tree = Prism.parse(Input.read(root)).value
    scan.scan(tree)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p scan.concerns(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value, modules)
  end
end
