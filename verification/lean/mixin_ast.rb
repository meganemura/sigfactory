# frozen_string_literal: true

require "prism"

# A single, non-repeating lexical scope with ordinary constants. Only
# slot names leave the parser. Initial object tokens must avoid fresh:.
module MixinAst
  extend self

  def ident(name)
    raise ArgumentError unless name.to_s.match?(/\A[A-Za-z_][A-Za-z_0-9]*[!?]?\z/)
    name.to_s.inspect
  end

  def constant(name)
    raise ArgumentError if name.to_s == "Module" || !name.to_s.match?(/\A[A-Z][A-Za-z_0-9]*\z/)
    ident(name)
  end

  def statement(node)
    case node
    when Prism::ConstantWriteNode
      value = node.value
      slot = constant(node.name)
      if value.is_a?(Prism::ConstantReadNode)
        return ".assign #{slot} #{constant(value.name)}"
      end
      if value.is_a?(Prism::CallNode) && value.receiver.is_a?(Prism::ConstantReadNode) &&
          value.receiver.name == :Module && value.name == :new && !value.safe_navigation? &&
          !value.arguments && !value.block
        return %Q(.allocate #{slot} "fresh:#{node.location.start_offset}")
      end
    when Prism::CallNode
      args = node.arguments&.arguments
      raise ArgumentError unless args&.one? && args.first.is_a?(Prism::SymbolNode)
      name = ident(args.first.unescaped)
      if !node.receiver && node.name == :remove_const && !node.block
        return ".remove #{constant(args.first.unescaped)}"
      end
      block = node.block
      if node.receiver.is_a?(Prism::ConstantReadNode) && !node.safe_navigation? &&
          node.name == :define_method && block.is_a?(Prism::BlockNode) && !block.parameters &&
          block.body.is_a?(Prism::StatementsNode) && block.body.body.one? &&
          block.body.body.first.is_a?(Prism::SymbolNode)
        return ".define #{constant(node.receiver.name)} #{name}"
      end
    end
    raise ArgumentError, "unsupported mixin statement"
  end

  def extract(text)
    parsed = Prism.parse(text)
    raise ArgumentError unless parsed.success?
    statements = parsed.value.statements.body
    raise ArgumentError if statements.empty?
    "[#{statements.map { statement(_1) }.join(', ')}]"
  rescue ArgumentError
    nil
  end
end
