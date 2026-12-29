# frozen_string_literal: true

require_relative "origin_sites"

module Chain
  class BoundSites < OriginSites
    def single_arguments(modules)
      # Require one syntactic occurrence even across unrelated receivers.
      calls = ResponseRoute.nodes(@tree).grep(Prism::CallNode).group_by { _1.name.to_s }
      result = {}
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        next if key.last == "initialize" || !calls.fetch(key.last,[]).one?
        call = calls.fetch(key.last).first
        next unless !call.receiver || call.receiver.is_a?(Prism::SelfNode)
        pairs = Binding.match(params,call)
        next unless pairs.is_a?(Hash)
        _,owner,info = FieldLookup.first(modules,key)
        next unless owner == key && info[2] == key.last && info[1].is_a?(Integer)
        defs.each do |caller,bodies|
          next unless caller.take(2) == key.take(2) && bodies.one? && clean?(bodies.first)
          next unless ResponseRoute.nodes(bodies.first.body).include?(call)
          pairs.each do |name,(kind,expr)|
            next unless kind == :actual
            result[parameter_id(key,name)] = [caller,expr]
          end
        end
      end
      result
    end

    def binding_source(key,expr)
      node = defs.fetch(key).first
      writes = ResponseRoute.nodes(node).select do |part|
        part.type.to_s.match?(/local_variable.*(write|target)_node/) && part.name == expr.name
      end
      if node.parameters&.compact_child_nodes&.any? { |p| p.respond_to?(:name) && p.name == expr.name }
        return parameter_id(key,expr.name) if writes.empty? && node.body.body.one?
        return
      end
      return unless writes.one? && writes.first.is_a?(Prism::LocalVariableWriteNode)
      statements = node.body.body
      return unless statements.last == expr && statements[-2] == writes.first
      writes.first.value
    end

    def trace(roles,modules)
      roots,found = super
      links = {}
      expressions.merge(single_arguments(modules)).each do |id,(key,expr)|
        next unless roles.key?(id) && expr && !found.key?(id)
        kind,source = roles.fetch(id)
        next if kind == :join
        if expr.is_a?(Prism::LocalVariableReadNode) && expr.depth.zero?
          local = binding_source(key,expr)
          if local.is_a?(String)
            links[id] = local if kind == :forward && source == local
            next
          end
          next unless local && (kind == :literal || [kind,source] == [:unknown,:local_binding])
          next unless self.class.root?(:literal,local)
          expr = local
          kind = :literal
        end
        next unless self.class.root?(kind,expr)
        roots[id] = [expr.location.start_offset,expr.location.end_offset]
      end
      [roots,self.class.resolve(found.merge(roots),links)]
    end

    def self.groups(root,project,row)
      scan = new
      scan.load_tree(Prism.parse(Input.read(root)).value)
      origins = OriginLimits.groups([row],[project]).first
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      scan.trace(ValueLineage.groups(row,origins),modules)
    end

    def load_tree(tree)
      @tree = tree
      scan(tree)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::BoundSites.groups(*pair,data[i]) }
  Chain::BoundSites.report(groups)
  Chain::PaidLimits.measure(data,nil) do |chosen|
    p groups.each_with_index.flat_map { |(_,found),i|
      chosen.filter_map { |j,id| found[id] if i == j }.tally.values
    }.tally
  end
end
