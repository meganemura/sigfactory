# frozen_string_literal: true

require_relative "base_premises"
require_relative "field_lookup"

module Chain
  module BaseLookup
    def self.audit(modules,key,local,node)
      status,owner,info = FieldLookup.first(modules,key)
      return status unless owner
      return :shadowed unless owner == key
      return :unmatched unless local.local_body(owner,info)&.slice == node.slice
      scope,eigen,name = key
      marker = scope.delete_prefix("::")
      marker = "<#{marker}>" if eigen
      outcomes = modules.flat_map do |klass,mod|
        [false,true].filter_map do |side|
          next unless side || mod["class"]
          next unless mod.fetch(side ? "itself" : "objects",[]).include?(marker)
          _,found,source = FieldLookup.first(modules,[klass,side,name])
          next :gap unless found
          found == key && source == info ? :same : :override
        end
      end
      return :no_class if outcomes.empty?
      return :override if outcomes.include?(:override)
      outcomes.include?(:gap) ? :gap : :same
    end

    def self.report(data,pairs,tables)
      counts = Hash.new(0)
      data.each_with_index do |row,i|
        root = pairs[i].first
        base = Minimum.new(row.first).close([]) & (row[1] - row[4])
        scan = BasePremises.new
        syntax = scan.syntax(root)
        local = FieldLookup.new
        local.index_files(root,"app")
        scan.defs.each do |key,nodes|
          id = scan.method_id(key)
          next unless base.include?(id) && syntax.key?(id)
          counts[audit(tables[i],key,local,nodes.first)] += 1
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
  Chain::BaseLookup.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),triples,tables)
end
