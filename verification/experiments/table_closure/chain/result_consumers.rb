# frozen_string_literal: true

require_relative "consumer_anchors"
require_relative "callback_hosts"

module Chain
  class ResultConsumers < CallbackHosts
    def add_file(tree,path)
      @paths ||= {}.compare_by_identity
      ResponseRoute.nodes(tree).grep(Prism::DefNode).each { |node| @paths[node] = path }
      scan(tree)
    end

    def recorded_body(key,info)
      rows = defs.fetch(key,[])
      return unless rows.one? && info[2] == key.last
      node = rows.first
      node if @paths.fetch(node) == info[0] && node.location.start_line == info[1]
    end

    def pairs(body,mode)
      nodes = ResponseRoute.nodes(body)
      calls = nodes.grep(Prism::CallNode)
      return calls.map { |use| [use.receiver,use] } if mode == :direct
      stores = nodes.grep(Prism::LocalVariableWriteNode).group_by(&:name)
      calls.flat_map do |use|
        read = use.receiver
        next [] unless Prism::LocalVariableReadNode === read
        writes = stores.fetch(read.name,[])
        if mode == :strict
          next [] unless writes.one? && Prism::StatementsNode === body
          next [] unless body.body.include?(writes.first) && body.body.include?(use)
          next [] unless read.depth.zero? && writes.first.depth.zero?
          next [] if nodes.any? do |n|
            %i[def_node lambda_node block_node match_write_node].include?(n.type) ||
              (n.type.to_s.start_with?("local_variable_") && n.name == read.name &&
               n != writes.first && !(Prism::LocalVariableReadNode === n))
          end
        end
        writes.filter_map do |w|
          [w.value,use] if w.location.end_offset <= read.location.start_offset
        end
      end
    end

    def index(table,targets,mode: :direct)
      @owners = {}.compare_by_identity
      names = targets.map { |id| id.split(/[.#]/).last }.to_set
      seen = Set.new
      matched = Hash.new { |h,k| h[k] = Set.new }
      defs.each do |owner,definitions|
        definitions.each do |definition|
          next unless definition.body
          pairs(definition.body,mode).each do |call,use|
            next unless Prism::CallNode === call && names.include?(call.name.to_s)
            seen << call.name.to_s
            @owners[call] = owner
            kind,key,info = hosts(table,call)
            if kind == :receiver
              next unless Prism::ConstantReadNode === call.receiver || Prism::ConstantPathNode === call.receiver
              next if call.name == :new
              dest = origin(call,owner)
              next unless dest
              _,key,info = FieldLookup.first(table,dest)
            end
            next unless key && info[2] == key.last
            id = method_id(key)
            next unless targets.include?(id) && defs.fetch(key,[]).one?
            next unless @paths.fetch(defs[key].first) == info[0]
            next unless defs[key].first.location.start_line == info[1]
            matched[id] << use.name
          end
        end
      end
      targets.to_h do |id|
        status = if matched.key?(id)
                   matched[id].size == 1 ? :one : :several
                 elsif seen.include?(id.split(/[.#]/).last)
                   :name_only
                 else
                   :absent
                 end
        [id,status]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  projects = inputs.map(&:last)
  models = data.map { |row| Chain::ConsumerAnchors.new(row) }
  targets = inputs.map { Set.new }
  Chain::SyntaxExits.report(data,inputs.map(&:first),projects,detail: :sites) do |i,id,label|
    targets[i] << id if label[1] == 1 && models[i].classify(id) == :unused
  end
  groups = Hash.new { |h,k| h[k] = Set.new }
  inputs.each_with_index do |(root,_,probe,_),i|
    table = JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules")
    scan = Chain::ResultConsumers.new
    Dir.glob("#{root}/app/**/*.rb").reject { |f| f.include?("/vendor/") }.each do |file|
      scan.add_file(Prism.parse_file(file).value,file.sub(root,"/runbox/app"))
    end
    scan.index(table,targets[i],mode: ENV.fetch('MODE','direct').to_sym).each { |id,status| groups[status] << [i,id] }
  end
  masks = Chain::CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
  groups.each { |k,v| p [k,Chain::CohortCurve.counts(v,masks)] }
end
