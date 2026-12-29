# frozen_string_literal: true

require_relative "through_roots"

module Chain
  class CurrentStores < ThroughRoots
    def self.classify(call, key, producer)
      owner, name = producer
      receiver = call.receiver
      direct = receiver.is_a?(Prism::ConstantReadNode) && receiver.slice == owner
      internal = receiver.is_a?(Prism::SelfNode) && key.first == "::#{owner}" && !key[1]
      return unless direct || internal
      args = call.arguments&.arguments || []
      if call.name.to_s == "#{name}=" && args.one?
        return [direct ? :direct : :internal, args.first]
      end
      return [:bulk, nil] if call.name == :attributes=
      return unless call.name == :set
      opts = QueryPath.options(call)
      return [:dynamic, nil] unless args.one? && args.first.is_a?(Prism::KeywordHashNode) && opts
      [:scoped, opts.fetch(name.to_s)] if opts.key?(name.to_s)
    end

    def self.default_cycle?(tree, modules, key, expr, producer)
      return false unless expr.is_a?(Prism::CallNode) && !expr.receiver && !expr.arguments && !key[1]
      owner = key.first.delete_prefix("::")
      return false unless Relation.new(modules).lookup(modules.dig(owner, "objects"), expr.name.to_s) ==
                          "#{owner}::GeneratedAssociationMethods"
      tree.statements.body.grep(Prism::ClassNode).any? do |klass|
        next false unless klass.constant_path.slice == owner && klass.body.is_a?(Prism::StatementsNode)
        klass.body.body.grep(Prism::CallNode).any? do |call|
          next false unless !call.receiver && call.name == :belongs_to
          arg = call.arguments&.arguments&.first
          next false unless arg.is_a?(Prism::SymbolNode) && arg.unescaped == expr.name.to_s
          default = QueryPath.options(call)&.fetch("default", nil)
          next false unless default.is_a?(Prism::LambdaNode)
          ThroughRoots.generated(ScopeComposition.single(default.body), modules) == producer
        end
      end
    end

    def stores(tree, links, modules, reference)
      groups = Hash.new(0)
      uses(links, reference) do |origin, _, _, node|
        next unless origin == :unresolved
        producer = ThroughRoots.generated(node.receiver, modules)
        groups[producer] += 1 if producer
      end
      groups.map do |producer, count|
        rows = []
        defs.each do |key, bodies|
          bodies.each do |body|
            ResponseRoute.nodes(body).grep(Prism::CallNode).each do |call|
              kind, expr = CurrentStores.classify(call, key, producer)
              next unless kind
              cycle = CurrentStores.default_cycle?(tree, modules, key, expr, producer)
              rows << [kind, expr&.type, cycle]
            end
          end
        end
        { reads: count, stores: rows.tally }
      end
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
    scan = Chain::CurrentStores.new.initialize_mode([:branch, :short_circuit])
    scan.scan(tree)
    p scan.stores(tree, links, modules, inventory(project))
  end
end
