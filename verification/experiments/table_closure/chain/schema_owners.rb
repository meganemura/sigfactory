# frozen_string_literal: true

require_relative "schema_hints"
require_relative "field_lookup"

module Chain
  module SchemaOwners
    def self.state(modules,id,name)
      owner = id.delete_prefix(id[0] + ":::").split(/[.#@]/,2).first
      chain = modules.dig(owner,"objects")
      return :unknown unless chain
      return :non_model unless chain.include?("ActiveRecord::Base")
      status,key,_ = FieldLookup.first(modules,[owner,false,name])
      return status unless key
      return :generated if key.first.end_with?("::GeneratedAttributeMethods")
      :other_method
    end

    def self.report(data,pairs,tables)
      indexes = pairs.map { |root,_| SchemaHints.new.index(root) }
      counts = Hash.new(0)
      SingletonInputs.each(data) do |i,id,_|
        name = SchemaHints.label(id)
        index = indexes[i]
        next unless index.columns.key?(name) || index.casts.key?(name)
        counts[[id[0],state(tables[i],id,name)]] += 1
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::SchemaOwners.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),triples,tables)
end
