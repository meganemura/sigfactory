# frozen_string_literal: true

require_relative "consumer_bindings"
require_relative "pinned_dispatch"

module Chain
  class ConsumerGems < ConsumerBindings
    def self.report(data,runs,pairs,tables)
      targets = Hash.new { |h,k| h[k] = Set.new }
      SingletonInputs.each(data) do |i,id,kind|
        targets[i] << id if SingletonSends::KINDS.include?(kind) && id.start_with?("m:")
      end
      counts = Hash.new(0)
      pairs.each_with_index do |(root,project),i|
        scan = new
        uses = scan.collect(root,runs[i][5])
        names = scan.contexts.first
        reader = PinnedDispatch.new(root,project)
        index = Hash.new { |h,k| h[k] = [] }
        tables[i].each do |owner,mod|
          %w[own methods].each do |side|
            mod.fetch(side).each do |name,info|
              next unless Array === info && info.first.to_s.start_with?("/runbox/gems/")
              index[name] << [["::#{owner}",side == "own",name],info]
            end
          end
        end
        matches = Hash.new { |h,k| h[k] = [] }
        scan.bindings do |id,call,outer,key,state|
          next unless targets[i].include?(id) && uses[id].empty? && names[id.split(/[.#]/,2).last] == Set[:argument]
          next unless %i[receiver outside].include?(state)
          dest = scan.origin(outer,key)
          entries = if dest
                      _,owner,info = FieldLookup.first(tables[i],dest)
                      owner ? [[owner,info]] : []
                    else
                      index[outer.name.to_s]
                    end
          possible = entries.any? do |owner,info|
            params = reader.body(owner,info)&.parameters
            map = params && Binding.match(params,outer)
            Hash === map && map.any? { |_,(kind,arg)| kind == :actual && arg.equal?(call) }
          end
          matches[id] << (possible ? (dest ? :lookup : :name_only) : :unmatched)
        end
        matches.each_value { |states| counts[states.uniq.sort] += 1 }
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ConsumerGems.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,triples,tables)
end
