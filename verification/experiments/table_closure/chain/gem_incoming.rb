# frozen_string_literal: true

require_relative "residual_origins"

module Chain
  class GemIncoming < Source
    def self.paths(table)
      table.values.flat_map do |mod|
        %w[methods own].flat_map { |side| mod.fetch(side).values }
      end.grep(Array).map(&:first).grep(%r{\A/runbox/gems/.*\.rb\z}).uniq
    end

    def classify(root,table,gems,keys)
      scan(Prism.parse(Input.read(root)).value)
      index = Hash.new { |h,k| h[k] = [] }
      defs.each do |key,nodes|
        nodes.each do |node|
          node.parameters&.compact_child_nodes&.each do |param|
            next unless param.respond_to?(:name)
            id = parameter_id(key,param.name)
            next unless keys.include?(id)
            index[key.last.to_sym] << [id,node.parameters,param.name,key]
            index[:new] << [id,node.parameters,param.name,key] if key.last == "initialize"
          end
        end
      end
      hits = Hash.new { |h,k| h[k] = Set.new }
      skipped = 0
      files = GemIncoming.paths(table)
      files.each do |path|
        file = File.join(gems,path.delete_prefix("/runbox/gems/"))
        unless File.file?(file) && File.realpath(file).start_with?(File.realpath(gems)+"/") && (tree = Prism.parse_file(file)).success?
          skipped += 1
          next
        end
        ResponseRoute.nodes(tree.value).grep(Prism::CallNode).each do |call|
          next unless index.key?(call.name)
          index[call.name].each do |id,params,name,key|
            hits[id] << :name
            args = Binding.match(params,call)
            next unless Hash === args && args[name]&.first == :actual
            hits[id] << :actual
            yield hits[id],key,path,tree.value,call if block_given?
            hits[id] << :literal if Binding::LITERALS.key?(args[name].last.type)
          end
        end
      end
      p [files.size,skipped,keys.size,(keys - index.values.flatten(1).map(&:first)).size]
      hits
    end

    def self.report(data,projects,roots,tables,gems)
      targets = Hash.new { |h,k| h[k] = {} }
      ResidualOrigins.report(data,projects) do |i,id,edges|
        next unless edges.any? && edges.all? { |e| e.last == :no_visible_call }
        targets[i][id] = edges.map(&:first).uniq
      end
      groups = Hash.new { |h,k| h[k] = Set.new }
      targets.each do |i,rows|
        hits = new.classify(roots[i],tables[i],gems[i],rows.values.flatten.to_set)
        rows.each do |id,keys|
          state = %i[literal actual name].find { |s| keys.all? { |key| hits[key].include?(s) } }
          groups[state || :none] << [i,id]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  runs = quads.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::GemIncoming.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),quads.map { _1[1] },quads.map(&:first),tables,quads.map(&:last))
end
