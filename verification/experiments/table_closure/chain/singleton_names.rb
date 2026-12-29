# frozen_string_literal: true

require_relative "singleton_inputs"
require_relative "model_parameters"

module Chain
  class SingletonNames < Source
    def self.match(index,classes,messages)
      return :absent if classes.empty?
      return :unused if messages.empty?
      visible = classes.select do |klass|
        messages.all? { |name| FieldLookup.first(index,["::#{klass}",false,name.to_s])[1] }
      end
      return :gap if visible.empty?
      return :ambiguous unless visible.one?
      yield visible.first if block_given?
      classes.one? ? :unique : :narrowed
    end

    def survey(root,index)
      classes = index.keys.select { |k| index[k]["class"] && k.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/) }
        .group_by { |name| ModelParameters.key(name) }
      scan(Prism.parse(Input.read(root)).value)
      states = {}
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          matches = classes.fetch(param.name.to_s,[])
          uses = EntryRoles.messages(nodes.first,param)
          id = parameter_id(key,param.name)
          states[id] = SingletonNames.match(index,matches,uses) do |klass|
            yield id,klass,nodes.first,param if block_given?
          end
        end
      end
      states
    end

    def self.report(data,pairs,tables)
      states = pairs.map.with_index { |pair,i| new.survey(pair.first,tables[i]) }
      counts = Hash.new(0)
      SingletonInputs.each(data) do |i,id,kind|
        next unless %i[no_visible_call parameter_shape].include?(kind)
        counts[[kind,states[i].fetch(id,:unindexed)]] += 1
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::SingletonNames.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),triples,tables)
end
