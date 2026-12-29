# frozen_string_literal: true

require_relative "singleton_sends"
require_relative "ordinary"
require_relative "entry_roles"

module Chain
  class SingletonConsumers < Source
    def collect(root,requests)
      scan(Prism.parse(Input.read(root)).value)
      uses = Hash.new { |h,k| h[k] = Set.new }
      requests.each_value do |list|
        list.each { |r| uses[r.first] << r.last.first if r.first }
      end
      defs.each do |key,nodes|
        next unless nodes.one? && (body = nodes.first.body)
        nodes.first.parameters&.compact_child_nodes&.each do |param|
          next unless param.respond_to?(:name) && param.name
          uses[parameter_id(key,param.name)].merge(EntryRoles.messages(nodes.first,param).map(&:to_s))
        end
        walk = lambda do |node|
          next if Requirements::SCOPES.any? { |type| type === node }
          if Prism::CallNode === node && !node.safe_navigation?
            recv = node.receiver
            id = case recv
                 when Prism::InstanceVariableReadNode then field(key,recv.name) unless key[1]
                 when Prism::CallNode
                   dest = origin(recv,key)
                   method_id(dest) if dest && defs.fetch(dest,[]).one? && !recv.safe_navigation? && !recv.attribute_write?
                 end
            uses[id] << node.name.to_s if id
          end
          node.compact_child_nodes.each { |child| walk.call(child) }
        end
        walk.call(body)
      end
      uses
    end

    def self.width(names,masks)
      return :unused if names.empty?
      bits = names.map { |name| masks.fetch(name,0) }.reduce(:&)
      case bits.to_s(2).count("1")
      when 0 then :none
      when 1 then :single
      when 2..5 then :few
      else :many
      end
    end

    def self.report(data,runs,pairs,tables)
      profiles = pairs.map.with_index do |pair,i|
        uses = new.collect(pair.first,runs[i][5])
        _,masks = Ordinary.index(tables[i],uses.values.flat_map(&:to_a).to_set)
        uses.transform_values { |names| width(names,masks) }
      end
      counts = Hash.new(0)
      SingletonInputs.each(data) do |i,id,kind|
        next unless SingletonSends::KINDS.include?(kind)
        counts[[id[0],profiles[i].fetch(id,:unused)]] += 1
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::SingletonConsumers.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,triples,tables)
end
