# frozen_string_literal: true

require "prism"

# Recognize only def relay(xs) = xs.each { |x| yield x } and peers.
# Dispatch and the input contract need separate witnesses.
module YieldSource
  def self.single(params)
    return unless params && params.requireds.one? && params.optionals.empty? &&
                  !params.rest && params.posts.empty? && params.keywords.empty? &&
                  !params.keyword_rest && !params.block
    arg = params.requireds.first
    arg.name if arg.is_a?(Prism::RequiredParameterNode)
  end

  def self.only(body)
    body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
  end

  def self.read?(node, name)
    node.is_a?(Prism::LocalVariableReadNode) && node.depth.zero? && node.name == name
  end

  def self.selector(text)
    parsed = Prism.parse(text)
    return unless parsed.success?
    method = only(parsed.value.statements)
    return unless method.is_a?(Prism::DefNode) && !method.receiver
    producer(only(method.body), single(method.parameters))
  end

  def self.producer(call, slot)
    return unless call.is_a?(Prism::CallNode) && %i[each map tap].include?(call.name) &&
                  !call.safe_navigation? && !call.arguments && read?(call.receiver, slot)
    block = call.block
    return unless block.is_a?(Prism::BlockNode) && block.parameters.is_a?(Prism::BlockParametersNode) &&
                  block.parameters.locals.empty?
    site = only(block.body)
    return unless site.is_a?(Prism::YieldNode) && site.arguments&.arguments&.one?
    call.name if read?(site.arguments.arguments.first, single(block.parameters.parameters))
  end
end
