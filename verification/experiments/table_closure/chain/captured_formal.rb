# frozen_string_literal: true

require_relative "local_limits"

module Chain
  class CapturedFormal < LocalLimits
    def formal(read, key)
      return unless read.is_a?(Prism::LocalVariableReadNode)
      nodes = defs.fetch(key)
      return unless nodes.one?
      node = nodes.first
      params = node.parameters
      return unless params
      values = params.requireds + params.optionals + params.keywords + params.posts
      return unless values.any? { _1.respond_to?(:name) && _1.name == read.name }
      parts = ResponseRoute.nodes(node)
      return if parts.any? { |n| n != node && %i[def_node class_node module_node singleton_class_node].include?(n.type) }
      return if parts.grep(Prism::CallNode).any? { Requirements::REFLECTION.include?(_1.name) }
      return if parts.any? { |n| n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) && n.name == read.name }
      parents = {}
      parts.each { |n| n.compact_child_nodes.each { |child| parents[child] = n } }
      depth = 0
      cursor = read
      until cursor == node
        cursor = parents[cursor]
        return unless cursor
        depth += 1 if cursor.is_a?(Prism::BlockNode) || cursor.is_a?(Prism::LambdaNode)
      end
      parameter_id(key, read.name) if depth == read.depth
    end

    def reason(edge)
      expr, key = @origins[edge]
      group = super
      return group unless %i[implicit captured].include?(group)
      parts = ResponseRoute.nodes(defs.fetch(key).first)
      return :block_argument if parts.grep(Prism::BlockNode).any? do |block|
        block.locals.include?(expr.name)
      end
      return :written_capture if parts.any? { |n| n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) && n.name == expr.name }
      :other_binding
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::CapturedFormal.gather(*_1) }
  p runs.flat_map { _1[1].values }.tally
  data = Chain::PaidLimits.prepare(runs)
  Chain::PaidLimits.report(data, { captured: Chain::PaidLimits.measure(data,nil) }, pairs.map(&:last))
end
