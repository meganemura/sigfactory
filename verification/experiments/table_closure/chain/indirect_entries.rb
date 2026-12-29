# frozen_string_literal: true

require_relative "assignment_overlap"

module Chain
  class IndirectEntries < AssignmentOverlap
    def self.references(tree)
      refs = Hash.new { |h,k| h[k] = Set.new }
      ResponseRoute.nodes(tree).grep(Prism::CallNode).each do |call|
        block = call.block
        if block.is_a?(Prism::BlockArgumentNode) && block.expression.is_a?(Prism::SymbolNode)
          refs[block.expression.unescaped] << :block
        end
        args = call.arguments&.arguments || []
        args.each_with_index do |arg,i|
          if arg.is_a?(Prism::KeywordHashNode)
            arg.elements.grep(Prism::AssocNode).each do |pair|
              next unless pair.key.is_a?(Prism::SymbolNode) && %w[with if unless handler].include?(pair.key.unescaped)
              value = pair.value
              refs[value.unescaped] << :callback if value.is_a?(Prism::SymbolNode) || value.is_a?(Prism::StringNode)
            end
          end
          next unless arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)
          kind = if i.zero? && %i[method public_method instance_method public_instance_method].include?(call.name)
                   :reference
                 elsif i.zero? && %i[send public_send __send__].include?(call.name)
                   :dynamic
                 elsif call.name.to_s.match?(/\A(before_|after_|around_|validate\z|rescue_from\z|set_callback\z|on\z)/)
                   :callback
                 elsif arg.is_a?(Prism::SymbolNode)
                   :symbol
                 end
          refs[arg.unescaped] << kind if kind
        end
      end
      refs
    end

    def self.groups(root,row)
      graph,ids = row
      refs = references(Prism.parse(Input.read(root)).value)
      targets = ids.grep(/^p:/).select { |id| graph.rows.fetch(id,[]).any? { _1.stop == :no_visible_call } }
      rows = targets.filter_map do |id|
        name = id.split("#",2).last.delete_prefix("self.").split("(",2).first
        kinds = refs[name]
        kind = %i[reference dynamic block callback symbol].find { kinds.include?(_1) }
        [id,kind] if kind
      end.to_h
      p [targets.size,rows.size]
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::IndirectEntries.groups(pair.first,data[i]) }
  Chain::PaidLimits.report(data, Chain::IndirectEntries.trials(data,groups), pairs.map(&:last))
end
