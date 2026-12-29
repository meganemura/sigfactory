# frozen_string_literal: true

require_relative "outcome_limits"
require_relative "field_lookup"

module Chain
  class ProducerLimits < OutcomeLimits
    def self.producer(node,owner,eigen,modules)
      values = leaves(node.body)
      ResponseRoute.nodes(node).grep(Prism::ReturnNode).each do |exit_node|
        args = exit_node.arguments&.arguments || []
        return unless args.one?
        values.concat(leaves(args.first))
      end
      sends = values.compact.reject { form(_1) == :literal }
      return if sends.empty? || !sends.all?(Prism::CallNode)
      names = sends.map(&:name).uniq
      return unless names.one?
      return yield(sends) if block_given?
      name = names.first.to_s
      if sends.all? { !_1.receiver || _1.receiver.is_a?(Prism::SelfNode) }
        _,dest,info = FieldLookup.first(modules,[owner,eigen,name])
        return [:located,dest,info] if dest && info.last == name
        [:unlocated,name]
      else
        [:receiver,name]
      end
    end

    def self.groups(root,project,ids)
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      buckets = Hash.new { |h,k| h[k] = [] }
      scan.defs.each do |key,nodes|
        id = scan.method_id(key)
        next unless nodes.one? && ids.include?(id) && key.last != "initialize"
        source = producer(nodes.first,*key.take(2),modules)
        buckets[source] << id if source
      end
      repeated(buckets)
    end

    def self.repeated(buckets)
      buckets.flat_map do |source,ids|
        next [] if ids.size < 2
        kind = source.first
        kind = :wide if kind == :located && ids.size >= 7
        ids.map { |id| [id,kind] }
      end.to_h
    end

    def self.trials(data,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      cases = counts.keys.to_h { |kind| [kind,[kind]] }.merge(all_sends: counts.keys, resolved: %i[wide located])
      cases.transform_values { |kinds| PaidLimits.measure(OutcomeLimits.grant(data,groups,kinds),nil) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::ProducerLimits.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::ProducerLimits.trials(data,groups), pairs.map(&:last))
end
