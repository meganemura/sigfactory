# frozen_string_literal: true

require_relative "gem_incoming"

module Chain
  class GemOwner < GemIncoming
    def self.files(table,key)
      owner,singleton = key
      chain = table.dig(owner.delete_prefix("::"),singleton ? "itself" : "objects") || []
      chain.flat_map do |entry|
        eigen = entry.start_with?("<") && entry.end_with?(">")
        methods = table.dig(eigen ? entry[1...-1] : entry,eigen ? "own" : "methods") || {}
        methods.values.grep(Array).map(&:first)
      end.to_set
    end

    def self.classify_call(call,key,ancestor_file)
      recv = call.receiver
      return ancestor_file ? :shared_file : :implicit if !recv || Prism::SelfNode === recv
      constructor = Prism::CallNode === recv && recv.name == :new
      node = constructor ? recv.receiver : recv
      return :unknown unless Prism::ConstantReadNode === node || Prism::ConstantPathNode === node
      return :constant unless node.slice.delete_prefix("::") == key.first.delete_prefix("::")
      return :owner if (constructor && !key[1]) || (!constructor && (key[1] || key.last == "initialize"))
      :constant
    end

    def classify(root,table,gems,keys)
      cache = {}
      hits = super do |states,key,path,_,call|
        paths = cache[key] ||= GemOwner.files(table,key)
        states << GemOwner.classify_call(call,key,paths.include?(path))
      end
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
          next unless keys.all? { |key| hits[key].include?(:actual) }
          kind = %i[owner shared_file implicit unknown constant].find { |s| keys.all? { |key| hits[key].include?(s) } }
          groups[kind || :mixed] << [i,id]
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
  Chain::GemOwner.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),quads.map { _1[1] },quads.map(&:first),tables,quads.map(&:last))
end
