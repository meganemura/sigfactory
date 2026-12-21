# frozen_string_literal: true

require "prism"

# Syntax counts only. Never infer a callback phase from a method name.
HOOKS = %i[before_validation after_validation before_save after_save before_update after_update
           before_create after_create after_commit after_create_commit after_update_commit].freeze

# Index a single lexical body. Do not merge reopened constants or resolve
# inherited names. A link describes a possible entry, not execution.
def registrations(owner)
  statements = owner.body.is_a?(Prism::StatementsNode) ? owner.body.body : []
  defs = statements.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
  links = Hash.new { |h, k| h[k] = [] }
  statements.grep(Prism::CallNode).each do |call|
    next if call.receiver || !HOOKS.include?(call.name)
    args = call.arguments&.arguments || []
    args.grep(Prism::SymbolNode).each { links[_1.unescaped.to_sym] << [call.name, :body] }
    args.grep(Prism::KeywordHashNode).each do |options|
      options.elements.grep(Prism::AssocNode).each do |kv|
        next unless kv.key.is_a?(Prism::SymbolNode) && %w[if unless].include?(kv.key.unescaped)
        next unless kv.value.is_a?(Prism::SymbolNode)
        links[kv.value.unescaped.to_sym] << [call.name, :condition]
      end
    end
  end
  defs.each_with_object({}) do |(name, methods), index|
    next unless links.key?(name)
    link = methods.one? && links[name].one? ? links[name].first : :ambiguous
    methods.each { index[_1] = link }
  end
end

# Follow only the direct predicate of the first statement. Count OR
# operands in evaluation order, without assuming any of them returns.
def test_positions(method)
  return {} if method.parameters || !method.body.is_a?(Prism::StatementsNode)
  head = method.body.body.first
  return {} unless head.is_a?(Prism::IfNode) || head.is_a?(Prism::UnlessNode)

  stack = [head.predicate]
  terms = []
  until stack.empty?
    term = stack.pop
    if term.is_a?(Prism::OrNode)
      stack.push(term.right, term.left)
    else
      terms << term
    end
  end
  terms.each_with_index.to_h { |term, i| [term, [i, terms.size - i - 1]] }
end

ARGV.each do |root|
  counts = Hash.new(0)
  placement = Hash.new(0)
  Dir.glob("{app,lib}/**/*.rb", base: root).each do |file|
    parsed = Prism.parse_file(File.join(root, file))
    if !parsed.success?
      counts[:unparsed_files] += 1
      next
    end
    links = {}
    positions = {}
    stack = [[parsed.value, nil, nil]]
    until stack.empty?
      node, enclosing, parent = stack.pop
      links.merge!(registrations(node)) if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
      hook = if node.is_a?(Prism::DefNode)
               positions.merge!(test_positions(node)) if links[node].is_a?(Array)
               links[node]
             elsif node.is_a?(Prism::CallNode) && !node.receiver && HOOKS.include?(node.name)
               node.name
             elsif ![Prism::SingletonClassNode, Prism::ClassNode, Prism::ModuleNode].any? { node.is_a?(_1) }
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
      receiver = if node.is_a?(Prism::CallNode)
                   node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? :self : :other
                 else
                   :symbol
                 end
      counts[[match[1], shape, receiver, enclosing || :unknown]] += 1
      if enclosing.is_a?(Array) && enclosing.last == :body
        placement[[shape, positions.fetch(node, :unknown)]] += 1
      end
    end
  end
  puts "#{File.basename(root)} #{counts.inspect}"
  puts "Initial predicate [shape, [prior, later] OR operands] #{placement.inspect}" unless placement.empty?
end
