# frozen_string_literal: true

require "prism"

module RecordHistory
  module_function

  # Track one literal symbol through a fresh Hash and its local aliases.
  def symbol(node)
    node.unescaped if node.is_a?(Prism::SymbolNode) && node.slice.match?(/\A(:\w+|\w+:)\z/)
  end

  def tag(node)
    case node
    when Prism::NilNode then 0
    when Prism::StringNode then 1
    when Prism::IntegerNode then 2
    end
  end

  def extract(source, key)
    parsed = Prism.parse(source)
    return unless parsed.success?

    seed, *body, finish = parsed.value.statements.body
    return unless seed.is_a?(Prism::LocalVariableWriteNode) && seed.value.is_a?(Prism::HashNode)

    initial = "none"
    seed.value.elements.each do |pair|
      return unless pair.is_a?(Prism::AssocNode) && symbol(pair.key) && tag(pair.value)

      initial = "(some #{tag(pair.value)})" if symbol(pair.key) == key
    end
    aliases = [seed.name]
    tracked = ->(n) { n.is_a?(Prism::LocalVariableReadNode) && aliases.include?(n.name) }
    effects = body.filter_map do |stmt|
      if stmt.is_a?(Prism::LocalVariableWriteNode) && tracked.call(stmt.value)
        aliases << stmt.name
        next
      end
      return unless stmt.is_a?(Prism::CallNode) && tracked.call(stmt.receiver) &&
                    !stmt.safe_navigation? && !stmt.block

      args = stmt.arguments&.arguments || []
      if stmt.name == :clear && args.empty?
        ".replace none"
      elsif stmt.name == :delete && args.one? && symbol(args.first)
        symbol(args.first) == key ? ".replace none" : ".away"
      elsif stmt.name == :[]= && args.size == 2 && symbol(args.first) && tag(args.last)
        symbol(args.first) == key ? ".replace (some #{tag(args.last)})" : ".away"
      else
        return
      end
    end
    return unless tracked.call(finish)

    "#{initial} [#{effects.reverse.join(', ')}]"
  end
end
