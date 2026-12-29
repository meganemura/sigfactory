# frozen_string_literal: true

require_relative "stop_ancestry"
require_relative "signature_floor"

module Chain
  module AncestorEntries
    def self.lookup(modules,id)
      signature = SignatureFloor.method_key(id)
      return :unknown unless signature
      owner,mode,name = signature.delete_prefix("m:::").partition(/[.#]/)
      eigen = mode == "."
      chain = modules.dig(owner,eigen ? "itself" : "objects")
      index = chain&.index(eigen ? "<#{owner}>" : owner)
      return :unknown unless index && modules.dig(owner,eigen ? "own" : "methods")&.key?(name)
      chain.drop(index+1).each do |entry|
        singleton = entry.start_with?("<") && entry.end_with?(">")
        methods = modules.dig(singleton ? entry[1...-1] : entry,singleton ? "own" : "methods")
        return :gap unless methods
        next unless methods.key?(name)
        path = Array(methods[name]).first
        return :opaque unless String === path
        return path.start_with?("/runbox/gems/") ? :gem : :other
      end
      :absent
    end

    def self.report(data,tables)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          model = Minimum.new(row.first)
          roots = StopAncestry.roots(row.first,model.inputs.keys.to_set - model.close(paid))
          GapPartition.partition(row,paid).fetch([:stop]).each do |id|
            origins = roots.fetch(id)
            next unless origins.map(&:last).uniq == [:no_visible_call]
            kinds = origins.map { |root,_| lookup(tables[i],root) }.uniq
            counts[kinds.one? ? kinds.first : :mixed] += 1
          end
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::AncestorEntries.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),tables)
end
