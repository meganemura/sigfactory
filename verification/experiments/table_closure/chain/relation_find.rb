# frozen_string_literal: true

require_relative "query_inventory"

module Chain
  class RelationFind < QueryInventory
    def self.classify(call, modules)
      producer = call.receiver
      return :indirect unless producer.is_a?(Prism::CallNode) && call.name == :find_by
      return :indirect unless producer.receiver.is_a?(Prism::ConstantReadNode) ||
                              producer.receiver.is_a?(Prism::ConstantPathNode)
      return :custom unless %i[where preload].include?(producer.name)
      return :complex if call.block || producer.block || call.safe_navigation? || producer.safe_navigation?
      args = producer.arguments&.arguments || []
      return :arguments if args.empty? || args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      return :arguments if args.grep(Prism::KeywordHashNode).any? { _1.elements.any? { |e| !e.is_a?(Prism::AssocNode) } }
      keys = call.arguments&.arguments
      return :arguments unless keys&.one? && keys.first.is_a?(Prism::KeywordHashNode) &&
                               keys.first.elements.all? { _1.is_a?(Prism::AssocNode) }
      name = producer.receiver.slice.delete_prefix("::")
      return :model unless name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/) &&
                           modules.dig(name, "class") && modules.dig(name, "objects")&.include?("ActiveRecord::Base")
      lookup = Relation.new(modules)
      relation = modules.dig("#{name}::ActiveRecord_Relation", "objects")
      return :lookup unless relation&.include?("ActiveRecord::Relation") &&
                            lookup.lookup(modules.dig(name, "itself"), producer.name.to_s) == "ActiveRecord::Querying" &&
                            lookup.lookup(relation, producer.name.to_s) == "ActiveRecord::QueryMethods" &&
                            lookup.lookup(relation, "find_by") == "ActiveRecord::FinderMethods"
      [producer.name, "::#{name} | nil"]
    end

    def find_type(node, modules)
      if node.is_a?(Prism::CallNode) && node.name == :find_by && node.receiver.is_a?(Prism::CallNode)
        result = RelationFind.classify(node, modules)
        return result if result.is_a?(Array)
      end
      super
    end

    def trial(tree, modules, reference)
      baseline = QueryInventory.new.initialize_mode([:branch, :short_circuit])
      baseline.scan(tree)
      baseline.build
      prior = baseline.origins(modules, baseline.graph.rows.keys.grep(/^v:/))
      scan(tree)
      build
      current = origins(modules, graph.rows.keys.grep(/^v:/))
      raise "Changed baseline" unless prior.all? { current[_1] == _2 }
      rows = []
      visit = lambda do |node, parent|
        if node.is_a?(Prism::CallNode) && node.name == :find_by && node.receiver.is_a?(Prism::CallNode)
          role = RelationFind.classify(node, modules)
          rows << (role.is_a?(Array) ? [role.first, parent.type] : role)
        end
        node.compact_child_nodes.each { visit.call(_1, node) }
      end
      visit.call(tree, nil)
      extra = current.except(*prior.keys)
      { sites: rows.tally, added: extra.size,
        checks: extra.map { |id, (_, label)| reference.dig(id, 1) == label ? :agree : reference.dig(id, 0) }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::RelationFind.new.initialize_mode([:branch, :short_circuit])
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.trial(Prism.parse(Input.read(root)).value, modules, inventory(project))
end
