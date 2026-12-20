# frozen_string_literal: true

module VerifiedChanges
  module NullableUses
    # Check each immediate use of a nullable application result. For
    # keywords the slot indexes the explicit values before formal binding.
    def nullable_uses(defs, code)
      uses = []
      defs.each do |d|
        next unless d.node.body
        @current = d
        GeneratedConstructors.walk(d.node.body) do |node, parents|
          next if parents.any? { _1.is_a?(Prism::DefNode) || _1.is_a?(Prism::ClassNode) ||
                                 _1.is_a?(Prism::ModuleNode) || _1.is_a?(Prism::SingletonClassNode) }
          callee = target(node)
          next unless callee
          type = @types.fetch(callee.id)
          next unless type.end_with?("?") || type == "nil"
          proof = "(checkedAs #{kind(type)} (reuse #{callee.id} proof#{callee.id}))"
          row = { file: d.file, caller: d.key, target: callee.key, type: type,
                  line: node.location.start_line, offset: node.location.start_offset, use: :expression }
          if (slot = keyword_slot(node, parents))
            row.merge!(use: :keyword_value, keyword: slot[:key], send: slot[:send])
            proof = "deliver #{proof} [#{slot[:args].join(', ')}] #{slot[:index]} (by decide)"
          elsif parents.last.is_a?(Prism::LocalVariableWriteNode)
            row.merge!(use: :assignment, local: parents.last.name)
          end
          code << "def nullableUse#{uses.size} := #{proof}\n"
          uses << row
        end
      end
      uses
    end

    def keyword_slot(node, parents)
      call, args, hash, pair = parents.last(4)
      return unless call.is_a?(Prism::CallNode) && args.is_a?(Prism::ArgumentsNode) &&
                    hash.is_a?(Prism::KeywordHashNode) && pair.is_a?(Prism::AssocNode) && pair.value.equal?(node)
      keys = hash.elements.map do |entry|
        return unless entry.is_a?(Prism::AssocNode) && entry.key.is_a?(Prism::SymbolNode)
        entry.key.unescaped
      end
      return unless keys.uniq.size == keys.size
      slots = hash.elements.map.with_index do |entry, i|
        entry.value.location.start_offset == node.location.start_offset ? ".result" : ".other #{i}"
      end
      { send: call.name, key: pair.key.unescaped, args: slots, index: keys.index(pair.key.unescaped) }
    end
  end
end
