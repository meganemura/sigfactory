# frozen_string_literal: true

require_relative "path_finder"

module Chain
  class PathStores < PathFinder
    def self.reason(expr, model, owner, modules)
      return :other unless expr.is_a?(Prism::CallNode) && !expr.safe_navigation? && !expr.block
      lookup = Relation.new(modules)
      unless expr.receiver
        source = lookup.lookup(modules.dig(owner.delete_prefix("::"), "objects"), expr.name.to_s)
        return source ? :helper : :unknown
      end
      return :other unless [Prism::ConstantReadNode, Prism::ConstantPathNode].any? { expr.receiver.is_a?(_1) }
      name = expr.receiver.slice.delete_prefix("::")
      return :different unless "::#{name}" == model
      source = lookup.lookup(modules.dig(name, "itself"), expr.name.to_s)
      case expr.name
      when :new
        source == "ActiveRecord::Inheritance::ClassMethods" ? :constructor : :nonstandard_new
      when :create!
        source == "ActiveRecord::Persistence::ClassMethods" ? :creation_shape : :other
      when :find_by, :find_by!
        source == "ActiveRecord::Core::ClassMethods" ? :predicate : :other
      else
        :other
      end
    end

    def stores(tree, routes, modules, reference)
      targets = Hash.new { |h, k| h[k] = {} }
      measure_finders(tree, routes, modules, reference) do |id, model, write|
        targets[id][write.location.start_offset] = model if reference.dig(id, 0) == :untyped
      end
      build
      rows = targets.map do |id, seeds|
        writers = Lineage.writers(graph, modules, id)
        reasons = []
        defs.each do |key, bodies|
          next if key[1]
          bodies.each do |body|
            ResponseRoute.nodes(body).grep(Prism::InstanceVariableWriteNode).each do |node|
              next unless writers.include?(field(key, node.name))
              reasons << if seeds.key?(node.location.start_offset)
                           :path
                         else
                           PathStores.reason(node.value, seeds.values.first, key.first, modules)
                         end
            end
          end
        end
        reasons << :gap if writers.empty? || seeds.values.uniq.size != 1 ||
          writers.sum { graph.rows.fetch(_1).size } != reasons.size ||
          writers.any? { |w| graph.rows.fetch(w).any? { _1.stop == :complex_store } }
        reasons
      end
      { targets: rows.size, reasons: rows.flatten.tally, path_only: rows.count { _1.uniq == [:path] } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    scan = Chain::PathStores.new
    tree = Prism.parse(Input.read(root)).value
    scan.scan(tree)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p scan.stores(tree, Prism.parse_file(File.join(root, "config/routes.rb")).value, modules, inventory(project))
  end
end
