# frozen_string_literal: true

require_relative "lineage"

module Chain
  class Challenge < Lineage
    attr_reader :slots

    def calls_for(targets)
      index = Hash.new { |h, k| h[k] = [] }
      defs.each do |key, nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key, param.name)
          next unless targets.include?(id)
          name = key.last == "initialize" ? :new : key.last.to_sym
          index[name] << [key, params, param.name, id]
        end
      end
      index
    end

    def self.pattern(key)
      name = key.last == "initialize" ? "#{key.first.split('::').last}.new" : key.last
      /(?<![\w])#{Regexp.escape(name)}(?![\w!?])/
    end

    def check_tree(tree, index, expected)
      rows = []
      owners = {}
      defs.each do |key, nodes|
        nodes.each { owners[_1] = key }
      end
      visit = lambda do |node, caller|
        caller = owners[node] if node.is_a?(Prism::DefNode)
        caller = nil if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        if node.is_a?(Prism::CallNode) && index.key?(node.name)
          index.fetch(node.name).each do |key, params, param, id|
            if node.name == :new
              next unless node.receiver&.slice&.split("::")&.last == key.first.split("::").last
            end
            result = Binding.match(params, node)
            expr = result.fetch(param).last if result.is_a?(Hash)
            status = if result.is_a?(Symbol)
                       result
                     elsif caller && !caller[1] && expr.is_a?(Prism::InstanceVariableReadNode)
                       slot = field(caller, expr.name)
                       if expected.fetch(id).include?(slot)
                         :same_field
                       else
                         :other_field
                       end
                     elsif expr.is_a?(Prism::NilNode)
                       :nil
                     else
                       :other
                     end
            yield id, status, expr, caller if block_given?
            rows << [id, status, expr&.type, status == :same_field ? slot : nil]
          end
        end
        node.compact_child_nodes.each { visit.call(_1, caller) }
      end
      visit.call(tree, nil)
      rows
    end

    def stores(tree, fields, modules)
      relevant = fields.flat_map do |field|
        owner, name = field.delete_prefix("v:::").split("@", 2)
        modules.fetch(owner).fetch("objects").map { |ancestor| "v:::#{ancestor}@#{name}" }
      end.to_set
      found = Hash.new(0)
      dynamic = Hash.new(0)
      visit = lambda do |node, scope, ordinary|
        case node
        when Prism::ClassNode, Prism::ModuleNode
          raw = node.constant_path.slice
          scope = raw.start_with?("::") ? raw : "#{scope}::#{raw}"
          ordinary = false
        when Prism::DefNode
          ordinary = !node.receiver
        when Prism::SingletonClassNode
          ordinary = false
        when Prism::CallNode
          if %i[instance_variable_set remove_instance_variable attr_accessor attr_writer].include?(node.name)
            dynamic[node.name] += 1 if relevant.any? { _1.start_with?("v:#{scope}@") }
          end
        end
        if scope && node.class.name.start_with?("Prism::InstanceVariable") &&
           !node.is_a?(Prism::InstanceVariableReadNode)
          id = field([scope], node.name)
          found[[id, ordinary]] += 1 if relevant.include?(id)
        end
        node.compact_child_nodes.each { visit.call(_1, scope, ordinary) }
      end
      visit.call(tree, nil, false)
      mismatch = relevant.count do |id|
        graph.rows.fetch(id, []).count { _1.stop != :no_visible_write } != found[[id, true]]
      end
      { writes: found.values.sum, outside: found.sum { |(_, ordinary), n| ordinary ? 0 : n },
        mismatched: mismatch, dynamic: dynamic }
    end

    def challenge(tree, root, modules, slots)
      expanded = Insert.attach(graph, slots)
      absent = expanded.rows.keys.select { |id| expanded.rows[id].all? { _1.stop == :no_visible_write } }
      groups = Lineage.group(graph, modules, absent)
      stitched = Lineage.attach_writers(expanded, groups)
      groups.filter_map do |writers, fields|
        next unless fields.size > 1
        seeds = writers.to_h { [_1, "::Shop"] }
        targets = stitched.close(seeds).keys - expanded.close(seeds).keys - fields
        index = calls_for(targets)
        expected = targets.to_h { |id| [id, stitched.rows.fetch(id).map(&:source)] }
        rows = check_tree(tree, index, expected)
        others = rows.reject { _1[1] == :same_field }.map(&:first).uniq
        drift = index.values.flatten(1).map(&:last).uniq.select do |id|
          rows.select { _1.first == id && _1[1] == :same_field }.map(&:last).tally != expected.fetch(id).tally
        end
        others |= drift
        templates = Dir.glob(File.join(root, "app/views/**/*.{erb,builder}")).map { File.binread(_1) }
        hits = index.values.flatten(1).to_h do |key, _, _, id|
          [id, templates.sum { _1.scan(Challenge.pattern(key)).size }]
        end
        extras = hits.select { |_, n| n.positive? }.keys
        yield rows, hits, expected, fields if block_given?
        blocked = others | extras
        retained = targets - blocked
        loop do
          removed = retained.select { |id| (expected[id] & blocked).any? }
          break if removed.empty?
          retained -= removed
          blocked |= removed
        end
        { stores: stores(tree, fields + targets.grep(/^v:/), modules), drift: drift.size, targets: targets.size, parameters: hits.size, events: rows.map { _1[1] }.tally,
          unmatched: others.size, view_hits: hits.values.sum, view_targets: extras.size,
          union: (others | extras).size, retained: retained.size }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::Challenge.new.initialize_mode([:branch, :short_circuit])
  tree = Prism.parse(Input.read(root)).value
  scan.scan(tree)
  scan.index_files(root, project)
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  scan.converge(modules)
  p scan.challenge(tree, root, modules, scan.slots)
end
