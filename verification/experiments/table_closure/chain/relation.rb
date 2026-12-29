# frozen_string_literal: true

require_relative "arrays"

module Chain
  class Relation < Arrays
    attr_reader :routes

    def initialize(modules)
      super()
      @modules = modules
      @accepted = Set.new
      @routes = []
    end

    def valid_literal?(tag) = super || @accepted.include?(tag)

    def combine(types)
      return super unless @enabled.include?(:union) && types.none?(&:nil?) &&
                          types.any? { _1.include?(" | nil") }
      atoms = types.flat_map { _1.split(" | ") }.uniq
      return unless atoms.all? { Graph.exact?(_1) }
      (atoms.sort - ["nil"]).push("nil").join(" | ")
    end

    def lookup(chain, name)
      chain&.each do |entry|
        singleton = entry.start_with?("<") && entry.end_with?(">")
        owner = singleton ? entry[1...-1] : entry
        methods = @modules.dig(owner, singleton ? "own" : "methods")
        return unless methods
        return owner if methods.key?(name)
      end
      nil
    end

    def route(query)
      return :unsafe if query.safe_navigation? || query.block
      args = query.arguments&.arguments || []
      return :arity if args.empty? || args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      return :arity if args.one? && args.first.is_a?(Prism::KeywordHashNode) &&
                       args.first.elements.none? { _1.is_a?(Prism::AssocNode) }
      receiver = query.receiver
      return :indirect unless receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
      name = receiver.slice.delete_prefix("::")
      model = @modules[name]
      return :model unless model && model["class"] && model["objects"]&.include?("ActiveRecord::Base")
      return :class_lookup unless lookup(model["itself"], "where") == "ActiveRecord::Querying"
      relation = @modules.dig("#{name}::ActiveRecord_Relation", "objects")
      return :specialization unless relation&.include?("ActiveRecord::Relation")
      return :where_lookup unless lookup(relation, "where") == "ActiveRecord::QueryMethods"
      return :first_lookup unless lookup(relation, "first") == "ActiveRecord::FinderMethods"
      Graph.exact?("::#{name}") ? "::#{name} | nil" : :model
    end

    def edge(target, kind, key, expr, requires = [])
      if operation(expr) == :first && expr.receiver.is_a?(Prism::CallNode) && expr.receiver.name == :where
        tag = route(expr.receiver)
        routes << [target, kind, tag.is_a?(String) ? :candidate : tag]
        if tag.is_a?(String)
          @accepted << tag
          return graph.add(target, kind, literal: tag, requires: requires +
            [:lexical_self, :constant_identity, :relation_dispatch, :same_model, :first_optional])
        end
      end
      super
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  modes = [:branch, :short_circuit]
  modes << :union if ARGV[2] == "union"
  scan = Chain::Relation.new(modules).initialize_mode(modes)
  scan.scan(Prism.parse(Input.read(root)).value)
  scan.build
  results = scan.close({})
  affected = results.select { |_, a| a.requires.include?(:first_optional) }
  reference = inventory(project)
  direct = scan.routes.select { _1.last == :candidate }.map(&:first).uniq
  p candidates: direct.size, unresolved: (direct - affected.keys).flat_map { scan.graph.barriers(_1, results) }.tally
  p routes: scan.routes.map(&:last).tally, edges: scan.routes.map { _1[1] }.tally,
    targets: scan.routes.map(&:first).uniq.size, gained: affected.size,
    following: (affected.keys - scan.routes.map(&:first)).size,
    checks: affected.map { |k, a|
      status, type = reference[k]
      next :unchecked unless status == :typed
      type.split(" | ").sort == a.type.split(" | ").sort ? :agree : :different
    }.tally
end
