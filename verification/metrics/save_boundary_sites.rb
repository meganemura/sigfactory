# frozen_string_literal: true

require "prism"

# Syntax counts only. Never infer a callback phase from a method name.
HOOKS = %i[before_validation after_validation before_save after_save before_update after_update
           before_create after_create after_commit after_create_commit after_update_commit].freeze

ARGV.each do |root|
  counts = Hash.new(0)
  Dir.glob("{app,lib}/**/*.rb", base: root).each do |file|
    parsed = Prism.parse_file(File.join(root, file))
    if !parsed.success?
      counts[:unparsed_files] += 1
      next
    end
    stack = [[parsed.value, nil, nil]]
    until stack.empty?
      node, enclosing, parent = stack.pop
      hook = if node.is_a?(Prism::CallNode) && !node.receiver && HOOKS.include?(node.name)
               node.name
             elsif ![Prism::DefNode, Prism::ClassNode, Prism::ModuleNode].any? { node.is_a?(_1) }
               enclosing
             end
      node.compact_child_nodes.each { stack << [_1, hook, node] }
      next unless node.is_a?(Prism::CallNode) || node.is_a?(Prism::SymbolNode)
      name = node.is_a?(Prism::CallNode) ? node.name.to_s : node.unescaped
      match = /\A(saved_change_to|will_save_change_to)_(\w+)\?\z/.match(name)
      next unless match
      shape = if node.is_a?(Prism::SymbolNode)
                if parent.is_a?(Prism::AssocNode) && parent.value.equal?(node) &&
                   parent.key.is_a?(Prism::SymbolNode) && %w[if unless].include?(parent.key.unescaped)
                  parent.key.unescaped
                else
                  :symbol
                end
              elsif node.block || match[2] == "attribute"
                :other
              elsif !node.arguments
                :plain
              else
                args = node.arguments.arguments
                if args.one? && args.first.is_a?(Prism::KeywordHashNode) &&
                   args.first.elements.all? { |kv| kv.is_a?(Prism::AssocNode) && kv.key.is_a?(Prism::SymbolNode) && %w[from to].include?(kv.key.unescaped) }
                  :filtered
                else
                  :other
                end
              end
      counts[[match[1], shape, enclosing || :unknown]] += 1
    end
  end
  puts "#{File.basename(root)} #{counts.inspect}"
end
