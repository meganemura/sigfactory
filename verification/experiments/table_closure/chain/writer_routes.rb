# frozen_string_literal: true

require_relative "access"

module Chain
  class WriterRoutes < Access
    def scan(node, owner = nil, eigen = false)
      @attributes ||= Hash.new { |h, k| h[k] = [] }
      if (node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)) &&
         node.body.is_a?(Prism::StatementsNode)
        raw = node.constant_path.slice
        scope = raw.start_with?("::") ? raw : "#{owner}::#{raw}"
        node.body.body.each do |call|
          next unless call.is_a?(Prism::CallNode) && !call.receiver && call.name == :attribute
          arg = call.arguments&.arguments&.first
          @attributes["#{arg.unescaped}="] << scope if arg.is_a?(Prism::SymbolNode)
        end
      end
      super
    end

    def partition(routes, index, attributes: false, link: false)
      rows = routes.select { _1.first == :unknown }.group_by { _1[2] }
      if link
        rows.keys.each do |id|
          next unless id.start_with?("p:")
          sources = graph.rows.fetch(id, []).map(&:source).uniq
          next unless sources.one? && rows.key?(sources.first) && sources.first.start_with?("v:")
          rows[sources.first].concat(rows.delete(id))
        end
      end
      totals = Hash.new(0)
      rows.each_value do |uses|
        choices = uses.map { _1[3].to_s }.uniq.map do |name|
          index.fetch(name) | (attributes ? @attributes[name] : [])
        end
        common = choices.reduce(:&)
        kind = common.empty? ? :conflict : (common.one? ? :unique : :ambiguous)
        totals[kind] += 1
        totals[:"#{kind}_sites"] += uses.size
        totals[:requirements] += (1..choices.length).find do |n|
          choices.combination(n).any? { |subset| subset.reduce(:&).to_set == common.to_set }
        end
      end
      totals
    end

    def route(call, key, body, owners, reference)
      receiver = call.receiver
      return [:unsupported] if call.safe_navigation? || call.block || call.arguments&.arguments&.size != 1
      dest = origin(call, key)
      if dest
        return [:different] if dest[1] || !owners.include?(dest.first)
        return [:direct, dest.first]
      end
      case receiver
      when Prism::InstanceVariableReadNode
        return [:singleton] if key[1]
        id = field(key, receiver.name)
      when Prism::LocalVariableReadNode
        changes = ResponseRoute.nodes(body).select do |node|
          node.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) && node.name == receiver.name
        end
        if changes.any?
          write = changes.first
          if changes.one? && write.is_a?(Prism::LocalVariableWriteNode) &&
             body.is_a?(Prism::StatementsNode) && body.body.include?(write) &&
             write.location.end_offset < call.location.start_offset &&
             write.value.is_a?(Prism::CallNode) && write.value.name == :new && !write.value.safe_navigation?
            ctor = origin(write.value, key)
            if ctor && ctor.last == "initialize" && !ctor[1] && owners.include?(ctor.first)
              return [:constructor, ctor.first, local_id(key, receiver.name)]
            end
          end
          return [:local]
        end
        id = parameter_id(key, receiver.name)
        return [:local] unless parameters.fetch(key, []).include?(id)
      else
        return [:expression]
      end
      status, type = reference[id]
      return [:unknown, nil, id] unless status == :typed && Graph.exact?(type)
      [owners.include?(type) ? :compatible : :other_label, type, id]
    end

    def local_id(key, name) = [key, name]

    def audit(reference)
      original = defs.keys
      expand
      writers = generated.values.select { _1.first == :writer }.map(&:last)
      index = writers.group_by(&:last).transform_values { _1.map(&:first) }
      routes = []
      original.each do |key|
        next unless defs[key].one?
        body = defs[key].first.body
        walk = lambda do |node|
          next unless node
          next if [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode,
                   Prism::BlockNode, Prism::LambdaNode].any? { node.is_a?(_1) }
          if node.is_a?(Prism::CallNode) && node.attribute_write? && (owners = index[node.name.to_s])
            kind, owner, id = route(node, key, body, owners, reference)
            routes << [kind, owner, id, node.name, owners.length, node.receiver.class.name]
          end
          node.compact_child_nodes.each { walk.call(_1) }
        end
        walk.call(body)
      end
      yield routes, index if block_given?
      routed = routes.select { %i[compatible constructor].include?(_1.first) }
      partitions = [partition(routes, index), partition(routes, index, attributes: true),
                    partition(routes, index, attributes: true, link: true)]
      { partitions: partitions, routes: routes.map(&:first).tally, by_receiver: routes.map(&:last).tally,
        ambiguous: routes.count { _1[4] > 1 }, groups: routed.group_by { _1[2] }.values.map(&:size).tally,
        targets: routed.map { [_1[1], _1[3]] }.uniq.size }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::WriterRoutes.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  p scan.audit(inventory(ARGV.last))
end
