# frozen_string_literal: true

require_relative "boolean_exits"

module Chain
  class BooleanTable < GuardTable
    def propose(ids)
      propagate
      ids.each do |key|
        next unless leaks[key].positive? && values.fetch(key).subset?(Set["true","false","bool"])
        values[key] << "bool"
      end
      solve
    end

    def self.report(data,pairs)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          known = Minimum.new(row.first).close(paid)
          scan = BooleanExits.new
          scan.scan(Prism.parse(Input.read(pairs[i].first)).value)
          targets = row[1].grep_v(/^m:.*#initialize$/).to_set - row[4] - known
          candidates = scan.defs.filter_map do |key,nodes|
            id = scan.method_id(key)
            next unless targets.include?(id) && nodes.one? && ResultGuards.single_exit?(nodes.first)
            id if BooleanExits.screen(nodes.first) == :candidate
          end
          prior = new(row).solve
          trial = new(row).propose(candidates)
          [prior,trial].each_with_index do |table,j|
            supported = table.support.values.reduce(Set.new,:|)
            counts[[j,:checks]] += table.guards.size
            counts[[j,:inputs]] += table.guards.sum { |id| table.leaks[id] }
            counts[[j,:supported]] += supported.size
            counts[[j,:outside]] += (supported - known).size
          end
          counts[:new_sites] += (trial.guards - prior.guards).size
          counts[:lost_sites] += (prior.guards - trial.guards).size
          added = trial.support.values.reduce(Set.new,:|) - prior.support.values.reduce(Set.new,:|) - known
          counts[:new_supported] += added.size
          yield i,scan,added,candidates if block_given?
          (added - candidates).each do |id|
            gated = row.first.rows.fetch(id).any? { |e| e.kind == :gate && !known.include?(e.source) }
            counts[[:indirect,id[0],gated,trial.guards.include?(id)]] += 1
          end
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::BooleanTable.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
