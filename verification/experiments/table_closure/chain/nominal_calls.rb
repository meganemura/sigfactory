# frozen_string_literal: true

require_relative "nominal_seeds"

module Chain
  class NominalCalls < NominalSeeds
    attr_reader :arguments, :returns, :verified

    def self.locations(root)
      offset = 0
      files = Dir.glob("#{root}/app/**/*.rb").reject { _1.include?("/vendor/") }.sort
      files.map do |path|
        start = offset
        offset += File.read(path).count("\n") + 1
        [offset,path.delete_prefix(root),start]
      end
    end

    def resolve(call,key,locations)
      return if call.block || call.safe_navigation? || call.attribute_write? || call.name == :method_missing
      type = if call.receiver
               seed(call.receiver,key,receiver: true)
             elsif @modules.dig(key.first.delete_prefix("::"),"class")
               key[1] ? "singleton(#{key.first})" : key.first
             end
      indexed_target(type,call,locations)
    end

    attr_reader :expanded_calls

    def expanded_call(call)
      return call unless call.arguments
      changed = false
      args = call.arguments.arguments.flat_map do |arg|
        if Prism::SplatNode === arg && Prism::ArrayNode === arg.expression
          elements = arg.expression.elements
          return call if elements.any? { |e| Prism::SplatNode === e || Prism::KeywordHashNode === e }
          changed = true
          elements
        elsif Prism::KeywordHashNode === arg
          pairs = arg.elements.flat_map do |pair|
            next [pair] unless Prism::AssocSplatNode === pair && Prism::HashNode === pair.value
            changed = true
            pair.value.elements
          end
          return call unless pairs.all? { |p| Prism::AssocNode === p && Prism::SymbolNode === p.key }
          return call unless pairs.map { |p| p.key.unescaped }.uniq.size == pairs.size
          pairs.empty? ? [] : [arg.copy(elements: pairs)]
        else
          [arg]
        end
      end
      return call unless changed
      return call if args.any? { |n| Prism::SplatNode === n || Prism::ForwardingArgumentsNode === n }
      (@expanded_calls ||= Set.new) << call.location.start_offset
      call.copy(arguments: args.empty? ? nil : call.arguments.copy(arguments: args))
    end

    def nominal_bindings(params,call)
      call = expanded_call(call)
      return if call.block || call.attribute_write? || call.safe_navigation?
      return ({} unless call.arguments) unless params
      Binding.match(params.copy(block: nil),call,expand_rest: true)
    end

    def indexed_target(type,call,locations)
      return unless type
      singleton = type.start_with?("singleton(")
      name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
      owner,eigen,info = lookup(name,singleton,call.name.to_s)
      return unless Array === info && info[2] == call.name.to_s
      dest = ["::#{owner}",eigen,info[2]]
      return unless defs.key?(dest) && defs[dest].one? && dest.last != "initialize"
      definition = defs[dest].first
      line = definition.location.start_line
      _,file,start = locations.find { |limit,*| limit >= line }
      return unless file && info[0] == "/runbox/app#{file}" && info[1] == line-start
      return yield(dest,definition.parameters) if block_given?
      params = definition.parameters
      bindings = nominal_bindings(params,call)
      [dest,bindings] if Hash === bindings
    end

    def connect(row,tree,locations)
      g,*rest = extend_row(row,tree)
      @arguments = Graph.new
      @returns = {}
      @verified = {}
      @known = g.close.merge(@known)
      calls = ResponseRoute.nodes(tree).grep(Prism::CallNode).group_by(&:name)
      accepted = Hash.new { |h,k| h[k] = Set.new }
      defs.each do |key,ds|
        next unless ds.one?
        d = ds.first
        next unless Prism::StatementsNode === d.body
        parts = ResponseRoute.nodes(d)
        next if parts.any? { |n| n != d && %i[def_node class_node module_node block_node lambda_node return_node].include?(n.type) }
        @rebound = parts.filter_map { |n| n.name if n.type.to_s.match?(/local_variable_.*(write|target)/) }.to_set
        parts.grep(Prism::CallNode).each do |call|
          dest,bindings = resolve(call,key,locations)
          next unless dest
          accepted[dest] << call
          bindings.each do |name,(mode,value)|
            formal = parameter_id(dest,name)
            type = Prism::LocalVariableReadNode === value ? nil : seed(value,mode == :default ? dest : key)
            if Graph.exact?(type)
              arguments.add(formal,:pass,literal: type,requires: [:fixed_definitions,:all_calls])
            else
              arguments.add(formal,:pass,stop: :unknown_value)
            end
          end
          next unless d.body.body.last == call && key.last != "initialize"
          id = method_id(key)
          source = method_id(dest)
          edges = g.rows.fetch(id,[])
          next unless g.rows.key?(source) && edges.count { |e| e.kind != :gate } == 1
          edge = edges.find { |e| e.kind != :gate }
          next unless edge.kind == :return && !Prism::LocalVariableReadNode.===(call.receiver)
          if edge.source == source
            verified[id] = source
            next
          end
          next unless edge.stop && edges.one?
          g.rows[id] = [Edge.new(:return,source,nil,nil,[:body_identity,:fixed_definitions],nil)]
          returns[id] = source
        end
      end
      accepted.each do |dest,sites|
        next unless sites == calls.fetch(dest.last.to_sym).to_set
        defs[dest].first.parameters&.compact_child_nodes&.each do |p|
          next unless p.respond_to?(:name)
          id = parameter_id(dest,p.name)
          edges = g.rows.fetch(id,[])
          next unless edges.one? && %i[no_visible_call parameter_shape].include?(edges.first.stop)
          next unless arguments.answer(id,{})
          g.rows[id] = arguments.rows.fetch(id)
        end
      end
      fresh = Graph.new
      fresh.rows.merge!(g.rows)
      [fresh,*rest]
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(5).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  rows = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  scans = []
  data = rows.map.with_index do |row,i|
    root,_,_,dir,gems = inputs[i]
    tree = Prism.parse(Input.read(root)).value
    audit = Chain::LateNames.new
    audit.inventory(dir,gems)
    p app: i, leaks: audit.leaks
    table = JSON.parse(File.read(File.join(dir,"out/table.json")))
    scans << Chain::NominalCalls.new(table,audit.named)
    Chain::CaseStrings.extend_row(row,tree)
  end
  trial = data.map.with_index do |row,i|
    scans[i].connect(row,Prism.parse(Input.read(inputs[i].first)).value,Chain::NominalCalls.locations(inputs[i].first))
  end
  results = {original: Chain::PaidLimits.measure(data,nil),
             reserved: Chain::PaidLimits.measure(data,nil,reserved: 4),
             calls: Chain::PaidLimits.measure(trial,nil,reserved: 4)}
  projects = inputs.map { |args| args[2] }
  Chain::PaidLimits.report(data,results,projects)
  scans.each_with_index do |scan,i|
    labels = inventory(projects[i])
    graph = trial[i].first
    bound = scan.arguments.rows.keys.select { |id| graph.rows[id].equal?(scan.arguments.rows[id]) }
    results = graph.close.slice(*(scan.added.keys | scan.returns.keys | bound))
    p app: i, verified: scan.verified.size, candidates: scan.arguments.rows.size,
      audit: results.map { |id,a| status,type = labels[id]; status == :typed ? (type == a.type ? :equal : :different) : status }.tally
  end
end
