# frozen_string_literal: true

require "prism"

module KeywordSites
  module_function

  # One local, one literal symbol and no implicit control flow.
  # The caller must separately establish primitive dispatch and initial state.
  def extract(method)
    return unless method.is_a?(Prism::DefNode) && method.body.is_a?(Prism::StatementsNode)
    params = method.parameters
    return unless params&.compact_child_nodes&.one? && params.requireds.first.is_a?(Prism::RequiredParameterNode)

    key = nil
    steps = method.body.body.map do |expr|
      return unless expr.is_a?(Prism::CallNode) && !expr.safe_navigation? && !expr.block
      receiver = expr.receiver
      return unless receiver.is_a?(Prism::LocalVariableReadNode) && receiver.depth.zero? &&
                    receiver.name == params.requireds.first.name

      args = expr.arguments&.arguments
      return unless args&.first.is_a?(Prism::SymbolNode)
      return unless args.first.slice.match?(/\A:[a-zA-Z_][a-zA-Z_0-9]*\z/)

      key ||= args.first.unescaped
      return unless key == args.first.unescaped

      case expr.name
      when :[]
        return unless args.size == 1
        :observe
      when :delete
        return unless args.size == 1
        :delete
      when :[]=
        return unless args.size == 2 && args.last.is_a?(Prism::NilNode)
        :insert
      else
        return
      end
    end
    [key, steps] if steps.include?(:observe)
  end
end
