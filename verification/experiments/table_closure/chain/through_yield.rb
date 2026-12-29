# frozen_string_literal: true

require_relative "through_uses"

module Chain
  class ThroughYield < ThroughUses
    OWNERS = { map: "Enumerable", reject: "Enumerable", each: "ActiveRecord::Delegation",
               select: "ActiveRecord::QueryMethods" }.freeze

    def self.boolean_exits?(method)
      return false unless method.body.is_a?(Prism::StatementsNode)
      bool = ->(node) { node.is_a?(Prism::TrueNode) || node.is_a?(Prism::FalseNode) }
      return false unless bool.call(method.body.body.last)
      nodes = ResponseRoute.nodes(method).drop(1)
      return false if nodes.any? { %i[def_node class_node module_node lambda_node].include?(_1.type) }
      returns = nodes.grep(Prism::ReturnNode)
      !returns.empty? && returns.all? do |node|
        args = node.arguments&.arguments
        args&.one? && bool.call(args.first)
      end
    end

    def yield_paths(links, modules, reference)
      lookup = Relation.new(modules)
      roles = []
      exits = {}
      uses(links, reference) do |origin, role, token, _, call, method, key|
        next unless links.key?(token) && %i[parameter symbol].include?(role)
        model = links.fetch(token)
        chain = modules.dig("#{model}::ActiveRecord_Associations_CollectionProxy", "objects")
        unless lookup.lookup(chain, call.name.to_s) == OWNERS.fetch(call.name)
          roles << :dispatch
          next
        end
        if role == :symbol
          name = call.block.expression.unescaped
          owner = lookup.lookup(modules.dig(model, "objects"), name)
          roles << [origin, owner == "#{model}::GeneratedAttributeMethods" ? :attribute : :other]
        else
          roles << [origin, call.name]
        end
        if ThroughYield.boolean_exits?(method)
          exits[method_id(key)] = :boolean
        elsif method.body.is_a?(Prism::StatementsNode) && method.body.body.last == call
          exits[method_id(key)] = :tail
        end
      end
      { roles: roles.tally, exits: exits.values.tally,
        checks: exits.filter_map { |id, kind| (reference.dig(id, 1) == "bool" ? :agree : reference.dig(id, 0) || :absent) if kind == :boolean }.tally }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    tree = Prism.parse(Input.read(root)).value
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    file = File.join(root, "config/initializers/inflections.rb")
    rules = File.file?(file) ? Chain::ThroughChain.inflections(Prism.parse_file(file).value) : {}
    links = {}
    Chain::ThroughChain.new(tree, modules, rules).summary { |o, k, t| links[[o, k]] = t if t.is_a?(String) }
    scan = Chain::ThroughYield.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    p scan.yield_paths(links, modules, inventory(project))
  end
end
