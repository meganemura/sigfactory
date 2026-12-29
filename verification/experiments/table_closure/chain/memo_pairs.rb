# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class MemoPairs < Source
    def self.family(value)
      return :literal if Binding::LITERALS.key?(value.type)
      return :other unless Prism::CallNode === value
      return :safe if value.safe_navigation?
      return :block if value.block
      return :constructor if value.name == :new
      return :chain if Prism::CallNode === value.receiver
      return :implicit unless value.receiver
      :explicit
    end

    def survey(root,open,kinds)
      scan(Prism.parse(Input.read(root)).value)
      stores = Hash.new { |h,k| h[k] = [] }
      defs.each do |key,nodes|
        next if key[1]
        nodes.each do |node|
          ResponseRoute.nodes(node).each do |part|
            next unless part.class.name.start_with?("Prism::InstanceVariable") && !part.is_a?(Prism::InstanceVariableReadNode)
            stores[field(key,part.name)] << [method_id(key),part,Prism::StatementsNode === node.body && node.body.body.last.equal?(part)]
          end
        end
      end
      open.filter_map do |id|
        next unless kinds[id] == :complex_store && id.start_with?("v:")
        writes = stores[id]
        next [:multiple,false] unless writes.one?
        method,write,tail = writes.first
        next [:other_store,false] unless Prism::InstanceVariableOrWriteNode === write
        [MemoPairs.family(write.value),tail && open.include?(method) && kinds[method] == :memoization]
      end
    end

    def self.report(data,pairs)
      PaidLimits.measure(data,nil) do |chosen|
        rows = data.flat_map.with_index do |(g,ids,extra,fees,missing,kinds),i|
          paid = chosen.filter_map { |j,key| key if i == j }.to_set
          open = (ids - missing).to_set - Minimum.new(g).close(paid | extra | fees)
          new.survey(pairs[i].first,open,kinds)
        end
        p rows.size,rows.tally
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::MemoPairs.report(data,pairs)
end
