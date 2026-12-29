# frozen_string_literal: true

require_relative "singleton_consumers"

module Chain
  class SingletonContexts < SingletonConsumers
    def self.context(call,parent)
      case parent
      when Prism::StatementsNode then parent.body.last.equal?(call) ? :tail : :discard
      when Prism::ArgumentsNode,Prism::AssocNode then :argument
      when Prism::LocalVariableWriteNode,Prism::InstanceVariableWriteNode then :store
      when Prism::IfNode,Prism::UnlessNode then :test
      when Prism::CallNode then :receiver
      else :other
      end
    end

    def contexts
      by_name = Hash.new { |h,k| h[k] = Set.new }
      direct = Hash.new { |h,k| h[k] = Set.new }
      defs.each do |key,nodes|
        nodes.each do |node|
          ResponseRoute.nodes(node).each do |parent|
            parent.compact_child_nodes.grep(Prism::CallNode).each do |call|
              kind = SingletonContexts.context(call,parent)
              by_name[call.name.to_s] << kind
              dest = origin(call,key)
              direct[method_id(dest)] << kind if dest && defs.fetch(dest,[]).one?
            end
          end
        end
      end
      [by_name,direct]
    end

    def self.report(data,runs,pairs)
      indexes = pairs.map.with_index do |pair,i|
        scan = new
        uses = scan.collect(pair.first,runs[i][5])
        [uses,*scan.contexts]
      end
      counts = Hash.new(0)
      SingletonInputs.each(data) do |i,id,kind|
        next unless SingletonSends::KINDS.include?(kind) && id.start_with?("m:")
        uses,names,direct = indexes[i]
        next unless uses[id].empty?
        key = id.split(/[.#]/,2).last
        contexts = names[key]
        state = contexts.empty? ? :absent : contexts.one? ? contexts.first : :mixed
        counts[[!direct[id].empty?,state]] += 1
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::SingletonContexts.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,pairs)
end
