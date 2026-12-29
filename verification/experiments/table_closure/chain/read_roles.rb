# frozen_string_literal: true

require_relative "store_budget"
require_relative "challenge"

module Chain
  class ReadRoles < StoreBudget
    def self.role(parent, outer, last)
      return :return if last
      case parent
      when Prism::CallNode
        return :safe_receiver if parent.safe_navigation?
        return :negation if parent.name == :!
        :receiver
      when Prism::ArgumentsNode
        outer.is_a?(Prism::ReturnNode) ? :explicit_return : :argument
      when Prism::AssocNode
        outer.is_a?(Prism::KeywordHashNode) ? :keyword : :pair
      when Prism::IfNode, Prism::UnlessNode then :condition
      when Prism::AndNode, Prism::OrNode then :short_circuit
      when Prism::InstanceVariableWriteNode then :field_store
      when Prism::LocalVariableWriteNode then :local_store
      else :other
      end
    end

    def roles(rows, chosen)
      selected = rows.select { |_, needs, _, _| needs.all? { chosen.include?(_1) } }
      events = []
      @keyword_parents = {}
      selected.each do |weight, _, (_, id), (_, key)|
        body = defs.fetch(key).first.body
        before = events.size
        visit = lambda do |node, parent, outer|
          next unless node
          next if [Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::DefNode,
                   Prism::BlockNode, Prism::LambdaNode].any? { node.is_a?(_1) }
          @keyword_parents[node] = outer if node.is_a?(Prism::KeywordHashNode)
          if node.is_a?(Prism::InstanceVariableReadNode) && field(key, node.name) == id
            last = body.is_a?(Prism::StatementsNode) && body.body.last.equal?(node)
            role = ReadRoles.role(parent, outer, last)
            events << [role, key, node, parent, outer]
          end
          node.compact_child_nodes.each { visit.call(_1, node, parent) }
        end
        visit.call(body, nil, nil)
        raise "Changed read population" unless events.size - before == weight
      end
      yield events if block_given?
      routes = events.filter_map do |role, key, node, _, outer|
        next unless %i[argument keyword].include?(role)
        @key = key
        call = role == :keyword ? @keyword_parents.fetch(outer) : outer
        call.is_a?(Prism::CallNode) ? match_field(call, node).first : :other
      end
      ids = selected.map { _1[2].last }.uniq
      seeds = ids.select { graph.rows.key?(_1) }.to_h { [_1, "::Shop"] }
      base = graph.close
      added = graph.close(seeds).except(*seeds.keys, *base.keys)
      carried = seeds.keys.to_set
      added.sort_by { |_, ans| ans.depth }.each do |id, _|
        carried << id if graph.rows.fetch(id).all? { |edge| !edge.message && carried.include?(edge.source) }
      end
      { routes: routes.tally, roles: events.map(&:first).tally, methods: events.map { _1[1] }.uniq.size, fields: ids.size,
        identity: carried.size - seeds.size, represented: seeds.size, reached: added.keys.map { _1[0] }.tally,
        sends: events.select { _1.first == :receiver }.map { _1[3].name }.uniq.size }
    end

    def reconcile(rows, chosen, modules, slots)
      ids = rows.select { |_, needs, _, _| needs.all? { chosen.include?(_1) } }.map { _1[2].last }.uniq
      expanded = Insert.attach(graph, slots)
      missing = expanded.rows.keys.select { |id| expanded.rows.fetch(id).all? { _1.stop == :no_visible_write } }
      groups = Lineage.group(graph, modules, missing)
      prior = groups.fetch(chosen.map(&:last).sort, [])
      [ids & prior, prior - ids, ids - prior, prior].map do |fields|
        seeds = (fields & expanded.rows.keys).to_h { [_1, "::Shop"] }
        answers = expanded.close(seeds).except(*expanded.close.keys, *seeds.keys)
        { fields: fields.size, represented: seeds.size, reached: answers.size }
      end
    end

    def self.best(rows, n)
      tokens = rows.flat_map { _1[1] }.uniq
      tokens.combination(n).max_by { score(rows, _1.to_set)[:reads] }.to_set
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scans = []
  all = []
  ARGV.each_slice(2).with_index do |(root, project), app|
    scan = Chain::ReadRoles.new.initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    rows, = scan.obligations(modules, inventory(project), app)
    scans << [scan, rows, root, project]
    all.concat(rows)
  end
  [1, 2].each do |budget|
    chosen = Chain::ReadRoles.best(all, budget)
    scans.each do |scan, rows, root, project|
      result = scan.roles(rows, chosen)
      p result unless result[:roles].empty?
      next unless budget == 2 && !result[:roles].empty?
      routes = Chain::Challenge.new.initialize_mode([:branch, :short_circuit])
      routes.scan(Prism.parse(Input.read(root)).value)
      routes.index_files(root, project)
      modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
      routes.converge(modules)
      p scan.reconcile(rows, chosen, modules, routes.slots)
    end
  end
end
