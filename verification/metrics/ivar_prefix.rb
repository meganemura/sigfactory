# frozen_string_literal: true

require "prism"

module IvarPrefix
  def self.extract(method, slot)
    return unless method.is_a?(Prism::DefNode) && !method.parameters && !method.receiver
    return unless method.body.is_a?(Prism::StatementsNode)

    wrappers = []
    method.body.body.each do |stmt|
      if stmt.is_a?(Prism::InstanceVariableWriteNode) && stmt.name != slot &&
         stmt.value.is_a?(Prism::StringNode) && !stmt.value.opening_loc&.slice&.start_with?("<<")
        return unless stmt.name.to_s.match?(/\A@[a-zA-Z0-9_]+\z/)
        wrappers << "literal #{stmt.name.to_s.dump}"
        next
      end
      node = stmt
      loop do
        case node
        when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
          wrappers << "assignRhs"
          node = node.value
        when Prism::IfNode, Prism::UnlessNode
          wrappers << "predicate"
          node = node.predicate
        when Prism::CallNode
          if node.receiver.is_a?(Prism::InstanceVariableReadNode) && node.receiver.name == slot
            expr = wrappers.reverse_each.reduce("Prefix.receiver") { |p, w| "(Prefix.#{w} #{p})" }
            return [node.location.start_line, node.location.start_column, node.name.to_s, expr]
          end
          wrappers << "receiverOf"
          node = node.receiver
        else
          return
        end
      end
    end
    nil
  end
end

module IvarPrefix
  def self.literal_callback(method, slot, rest)
    return unless method.is_a?(Prism::DefNode) && !method.parameters && !method.receiver
    return unless method.body.is_a?(Prism::StatementsNode) && method.body.body.size == 1

    stmt = method.body.body.first
    return unless stmt.is_a?(Prism::InstanceVariableWriteNode) && stmt.name != slot
    return unless stmt.name.to_s.match?(/\A@[a-zA-Z0-9_]+\z/) && stmt.value.is_a?(Prism::TrueNode)

    "(Prefix.literal #{stmt.name.to_s.dump} #{rest})"
  end
end
