# frozen_string_literal: true

require_relative "path_stores"

module Chain
  class HelperContract < PathStores
    def self.query(call, modules)
      return unless %i[find_by find_by!].include?(call.name) && call.arguments&.arguments&.one?
      arg = call.arguments.arguments.first
      return unless arg.is_a?(Prism::KeywordHashNode) && arg.elements.all? { _1.is_a?(Prism::AssocNode) }
      return unless [Prism::ConstantReadNode, Prism::ConstantPathNode].any? { call.receiver.is_a?(_1) }
      name = call.receiver.slice.delete_prefix("::")
      return unless Graph.exact?("::#{name}") && modules.dig(name, "objects")&.include?("ActiveRecord::Base")
      chain = modules.dig(name, "itself") || []
      core = "ActiveRecord::Core::ClassMethods"
      lookup = Relation.new(modules)
      return unless chain.include?(core) && lookup.lookup(chain, call.name.to_s) == core &&
                    lookup.lookup(chain, "find_by") == core &&
                    lookup.lookup(chain.drop(chain.index(core) + 1), "find_by") == "ActiveRecord::Querying"
      rel = modules.dig("#{name}::ActiveRecord_Relation", "objects")
      "::#{name}" if lookup.lookup(rel, "find_by") == "ActiveRecord::FinderMethods"
    end

    def self.hypotheses(rows)
      rows.values.flat_map do |values|
        helpers = values.grep(Array).uniq
        tags = values.grep(String).uniq
        next [] unless helpers.one? && tags.one? && values.none?(&:nil?)
        [[helpers.first, tags.first]]
      end.uniq
    end

    def contracts(tree, routes, modules, reference, proposals: nil)
      paths = {}
      measure_finders(tree, routes, modules, {}) { |_, tag, write| paths[write.location.start_offset] = tag }
      build
      lookup = Relation.new(modules)
      rows = Hash.new { |h, k| h[k] = [] }
      defs.each do |key, bodies|
        next if key[1] || !bodies.one?
        ResponseRoute.nodes(bodies.first).grep(Prism::InstanceVariableWriteNode).each do |write|
          id = field(key, write.name)
          call = write.value
          tag = paths[write.location.start_offset]
          if call.is_a?(Prism::CallNode) && !call.block && !call.safe_navigation?
            if !call.receiver && !call.arguments
              owner = lookup.lookup(modules.dig(key.first.delete_prefix("::"), "objects"), call.name.to_s)
              tag = [owner, call.name] if owner == "Devise::Controllers::Helpers"
            else
              tag ||= HelperContract.query(call, modules)
            end
          end
          rows[id] << tag
        end
      end
      rows.select! do |id, values|
        edges = graph.rows.fetch(id, [])
        edges.size == values.size && edges.none? { _1.stop == :complex_store } &&
          Lineage.writers(graph, modules, id) == [id]
      end
      (proposals || HelperContract.hypotheses(rows)).map do |helper, tag|
        selected = rows.select { |_, values| values.include?(helper) }
        covered = selected.select { |_, values| (values - [helper, tag]).empty? }
        { fields: selected.size, covered: covered.size, writes: covered.values.sum(&:size),
          helper: covered.values.sum { _1.count(helper) },
          checks: covered.keys.map { QueryAudit.compare([tag.delete_prefix("::")], reference[_1]) }.tally }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    scan = Chain::HelperContract.new.initialize_mode([:branch, :short_circuit])
    tree = Prism.parse(Input.read(root)).value
    scan.scan(tree)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p scan.contracts(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value, modules, inventory(project))
  end
end
