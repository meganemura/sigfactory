# frozen_string_literal: true

require_relative "query_pool"

module Chain
  class QueryJoin < QueryPool
    def self.association(tree, token, modules)
      owner, reader = token
      model = owner.delete_suffix("::GeneratedAssociationMethods")
      return unless model.match?(/\A[A-Z]\w*\z/)
      declarations = tree.statements.body.grep(Prism::ClassNode).select do |node|
        node.constant_path.slice == model && node.body.is_a?(Prism::StatementsNode)
      end.flat_map { _1.body.body }.grep(Prism::CallNode).select do |node|
        arg = node.arguments&.arguments&.first
        !node.receiver && %i[has_many has_one belongs_to].include?(node.name) &&
          arg.is_a?(Prism::SymbolNode) && arg.unescaped == reader.to_s
      end
      return unless declarations.one?
      decl = declarations.first
      return unless decl.name == :has_many && !decl.block
      args = decl.arguments.arguments
      return unless args.size == 2 || (args.size == 3 && args[1].is_a?(Prism::LambdaNode))
      return unless args.last.is_a?(Prism::KeywordHashNode)
      pairs = args.last.elements
      return unless pairs.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
      keys = pairs.map { _1.key.unescaped }
      return unless keys.uniq == keys && (keys - %w[class_name inverse_of]).empty?
      value = pairs.find { _1.key.unescaped == "class_name" }&.value
      return unless value.is_a?(Prism::StringNode)
      target = value.unescaped
      return unless target.match?(/\A[A-Z]\w*\z/) && modules.dig(target, "objects")&.include?("ActiveRecord::Base")
      lookup = Relation.new(modules)
      return unless modules.dig(model, "objects")&.include?("ActiveRecord::Base")
      modules.each_value do |info|
        next unless info["class"] && info["objects"]&.include?(model)
        return unless lookup.lookup(info["objects"], reader.to_s) == owner
      end
      %w[Associations_CollectionProxy AssociationRelation].each do |suffix|
        chain = modules.dig("#{target}::ActiveRecord_#{suffix}", "objects")
        return unless lookup.lookup(chain, "find_by") == "ActiveRecord::FinderMethods"
      end
      "::#{target} | nil"
    end

    def joined(tree, modules, reference)
      contracts = {}
      roles = []
      slots = {}
      measure_pool(tree, modules) do |token, call, key, method|
        tag = contracts.fetch(token) { contracts[token] = QueryJoin.association(tree, token, modules) }
        next unless tag && !call.safe_navigation? && !call.receiver.safe_navigation?
        args = call.arguments&.arguments
        next unless args&.one? && args.first.is_a?(Prism::KeywordHashNode) &&
                    args.first.elements.all? { _1.is_a?(Prism::AssocNode) }
        nodes = ResponseRoute.nodes(method)
        same = ->(n) { n && n.location.start_offset == call.location.start_offset && n.location.end_offset == call.location.end_offset }
        setter = nodes.grep(Prism::CallNode).find { |n| n.attribute_write? && same.call(n.arguments&.arguments&.last) }
        if setter
          yield setter, key, tag if block_given?
          roles << :setter
          next
        end
        roles << :other
        next unless method.body.is_a?(Prism::StatementsNode) && method.body.body.one?
        write = method.body.body.first
        next unless write.is_a?(Prism::InstanceVariableWriteNode) && write.value.is_a?(Prism::IfNode)
        branch = write.value
        next unless branch.subsequent.is_a?(Prism::ElseNode)
        arms = [branch.statements, branch.subsequent.statements]
        next unless arms.all? { _1&.body&.one? }
        next unless same.call(arms.last.body.first) && find_type(arms.first.body.first, modules)&.last == tag
        next if nodes.any? { _1.is_a?(Prism::ReturnNode) }
        roles[-1] = :joined
        slots[method_id(key)] = tag
        id = field(key, write.name)
        edges = graph.rows.fetch(id, [])
        locations = ResponseRoute.nodes(tree).select do |n|
          n.class.name.match?(/InstanceVariable.*(?:Write|Target)Node/) && n.name == write.name
        end
        slots[id] = tag if locations.one? && edges.size == 2 && edges.all? { _1.kind == :write }
      end
      { contracts: contracts.values.compact.size, roles: roles.tally,
        checks: slots.map { |id, tag| [id[0], reference.dig(id, 1) == tag ? :agree : :other] }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::QueryJoin.new.initialize_mode([:branch, :short_circuit])
  tree = Prism.parse(Input.read(root)).value
  scan.scan(tree)
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.joined(tree, modules, inventory(project))
end
