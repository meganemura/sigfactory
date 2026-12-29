# frozen_string_literal: true

require_relative "query_return"

module Chain
  class QueryPool < QueryReturn
    def self.indirect(tree)
      ResponseRoute.nodes(tree).grep(Prism::CallNode).select do |call|
        call.name == :find_by && call.receiver.is_a?(Prism::CallNode) &&
          RelationFind.classify(call, {}) == :indirect
      end
    end

    def self.root(call)
      node = call.receiver
      node = node.receiver while node.is_a?(Prism::CallNode)
      node&.type || :implicit
    end

    def self.producer(call, types, modules)
      producer = call.receiver
      return unless producer.receiver.is_a?(Prism::InstanceVariableReadNode)
      return if producer.arguments || producer.block || call.block || types.empty?
      return if types.any?(&:nil?) || !types.uniq.one?
      atoms = types.first.split(" | ") - ["nil"]
      return unless atoms.one? && Graph.exact?(atoms.first) && atoms.first.start_with?("::")
      name = atoms.first.delete_prefix("::")
      owner = Relation.new(modules).lookup(modules.dig(name, "objects"), producer.name.to_s)
      return unless owner == "#{name}::GeneratedAssociationMethods"
      [owner, producer.name]
    end

    def measure_pool(tree, modules)
      rows, = obligations(modules, {}, 0)
      needs = rows.to_h { |_, inputs, (_, id), (_, key)| [[id, key], inputs.map(&:last)] }
      labels = origins(modules, needs.values.flatten.uniq)
      groups = Hash.new { |h, k| h[k] = [] }
      defs.each do |key, bodies|
        next unless bodies.one?
        QueryPool.indirect(bodies.first).each do |call|
          next if ResponseRoute.nodes(bodies.first).drop(1).any? do |node|
            %i[def_node class_node module_node block_node lambda_node].include?(node.type) &&
              node.location.start_offset <= call.location.start_offset && node.location.end_offset >= call.location.end_offset
          end
          receiver = call.receiver.receiver
          next unless receiver.is_a?(Prism::InstanceVariableReadNode)
          id = field(key, receiver.name)
          inputs = needs.fetch([id, key], [])
          token = QueryPool.producer(call, inputs.map { labels.dig(_1, 1) }, modules)
          groups[token] << [id, inputs] if token
          yield token, call, key, bodies.first if token && block_given?
        end
      end
      { roots: QueryPool.indirect(tree).map { QueryPool.root(_1) }.tally,
        groups: groups.values.map { |g| [g.size, g.map(&:first).uniq.size, g.flat_map(&:last).uniq.size] }.sort }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::QueryPool.new.initialize_mode([:branch, :short_circuit])
  tree = Prism.parse(Input.read(root)).value
  scan.scan(tree)
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.measure_pool(tree, modules)
end
