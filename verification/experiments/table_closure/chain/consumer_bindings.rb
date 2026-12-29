# frozen_string_literal: true

require_relative "singleton_contexts"
require_relative "binding"

module Chain
  class ConsumerBindings < SingletonContexts
    def self.outer(call,parents)
      parent = parents[call]
      if Prism::AssocNode === parent
        return unless parent.value.equal?(call)
        hash = parents[parent]
        return unless Prism::KeywordHashNode === hash
        parent = parents[hash]
      end
      return unless Prism::ArgumentsNode === parent
      outer = parents[parent]
      outer if Prism::CallNode === outer
    end

    def bindings
      rows = Hash.new { |h,k| h[k] = [] }
      defs.each do |key,nodes|
        nodes.each do |node|
          parents = {}
          ResponseRoute.nodes(node).each { |part| part.compact_child_nodes.each { |child| parents[child] = part } }
          parents.keys.grep(Prism::CallNode).each do |call|
            source = origin(call,key)
            next unless source && defs.fetch(source,[]).one?
            outer = ConsumerBindings.outer(call,parents)
            state = if !outer
                      :not_send
                    elsif !(dest = origin(outer,key))
                      :receiver
                    elsif !defs.fetch(dest,[]).one?
                      :outside
                    else
                      params = defs.fetch(dest).first.parameters
                      match = params && Binding.match(params,outer)
                      if Hash === match && match.any? { |_,(kind,expr)| kind == :actual && expr.equal?(call) }
                        :bound
                      else
                        :shape
                      end
                    end
            yield method_id(source),call,outer,key,state if block_given?
            rows[method_id(source)] << state
          end
        end
      end
      rows
    end

    def self.report(data,runs,pairs)
      indexes = pairs.map.with_index do |pair,i|
        scan = new
        uses = scan.collect(pair.first,runs[i][5])
        [uses,scan.contexts.first,scan.bindings]
      end
      counts = Hash.new(0)
      SingletonInputs.each(data) do |i,id,kind|
        next unless SingletonSends::KINDS.include?(kind) && id.start_with?("m:")
        uses,names,bindings = indexes[i]
        next unless uses[id].empty? && names[id.split(/[.#]/,2).last] == Set[:argument]
        states = bindings[id].uniq
        counts[states.empty? ? :no_direct : states.one? ? states.first : states.sort] += 1
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ConsumerBindings.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,pairs)
end
