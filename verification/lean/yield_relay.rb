# frozen_string_literal: true

require_relative "yield_guard"

# All invocation sites must use the same producer contract.
class YieldRelay
  include YieldGuard

  def self.extract(text)
    reader = new
    body = reader.extract(text)
    [reader.selector, body] if body && reader.selector
  end

  attr_reader :selector

  def lower(stmt, slot)
    raise ArgumentError if stmt.is_a?(Prism::YieldNode)
    return super unless stmt.is_a?(Prism::CallNode)

    name = YieldSource.producer(stmt, slot)
    raise ArgumentError unless name && (!selector || selector == name)
    @selector = name
    ".emit"
  end
end
