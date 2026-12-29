# frozen_string_literal: true

require_relative "boolean_table"
require_relative "pinned_dispatch"

module Chain
  module BooleanRisks
    def self.risk(body)
      forms = BooleanExits.exits(body).map { |expr| BooleanExits.form(expr) }
      return :literal if forms.include?(:literal)
      return :nil if forms.include?(:nil)
      return :index if forms.include?(:match_index)
      return :only_bool if forms == [:boolean]
      :unknown
    end

    def self.report(data,pairs,tables)
      counts = Hash.new(0)
      BooleanTable.report(data,pairs) do |i,scan,added,candidates|
        local = FieldLookup.new
        local.index_files(pairs[i].first,"app")
        reader = PinnedDispatch.new(*pairs[i].take(2))
        entries = Hash.new { |h,k| h[k] = [] }
        tables[i].each do |owner,mod|
          %w[methods own].each do |side|
            mod.fetch(side).each do |name,info|
              next unless Array === info && String === info.first
              entries[name] << [["::#{owner}",side == "own",name],info]
            end
          end
        end
        counts[:indirect] += (added - candidates).size
        scan.defs.each do |key,nodes|
          id = scan.method_id(key)
          next unless added.include?(id) && candidates.include?(id)
          calls = BooleanExits.exits(nodes.first).grep(Prism::CallNode)
          states = calls.flat_map do |call|
            entries[call.name.to_s].filter_map do |owner,info|
              body = local.local_body(owner,info) || reader.body(owner,info)
              next unless body && reader.accepts?(body.parameters,call)
              risk(body)
            end
          end
          state = %i[literal nil index unknown only_bool].find { |kind| states.include?(kind) }
          counts[state || :no_body] += 1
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
  Chain::BooleanRisks.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),triples,tables)
end
