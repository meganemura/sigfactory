# frozen_string_literal: true

require_relative "singleton_overlap"
require_relative "assignment_sources"

module Chain
  module SharedStore
    def self.audit(scan,isolated)
      stores = Hash.new(0)
      scan.defs.each do |key,nodes|
        next if key[1]
        nodes.each do |node|
          ResponseRoute.nodes(node).each do |part|
            next unless part.type.to_s.match?(/\Ainstance_variable_.*(?:write|target)_node\z/)
            stores[scan.field(key,part.name)] += 1
          end
        end
      end
      scan.defs.filter_map do |key,nodes|
        next if key[1] || !isolated.include?(scan.method_id(key))
        next :multiple_defs unless nodes.one?
        body = nodes.first.body
        tail = body.body.last if Prism::StatementsNode === body
        next :other_exit unless Prism::InstanceVariableWriteNode === tail
        field = scan.field(key,tail.name)
        next :outside unless isolated.include?(field)
        next :multiple_writes unless stores[field] == 1
        parts = ResponseRoute.nodes(nodes.first) - nodes
        next :control if parts.any? { |n| %i[return_node def_node class_node module_node singleton_class_node].include?(n.type) }
        next :reflection if parts.grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
        :candidate
      end.tally
    end

    def self.report(data,pairs)
      counts = Hash.new(0)
      SingletonOverlap.report(data,pairs) do |scan,isolated,_|
        audit(scan,isolated).each { |k,v| counts[k] += v }
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::SharedStore.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
