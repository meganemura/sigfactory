# frozen_string_literal: true

require_relative "predicate_delegates"

module SuperWrite
  def self.count(sources)
    shapes = []
    PredicateDelegates.count(sources) do |method, calls|
      body = method.body
      unless body.is_a?(Prism::StatementsNode) && calls.one? && body.body.include?(calls.first)
        shapes << :nested
        next
      end
      at = body.body.index(calls.first)
      yield body.body, at if block_given?
      writes = body.body.grep(Prism::InstanceVariableWriteNode)
      if writes.one? && body.body.size == 2 && !calls.first.block
        rhs = writes.first.value.is_a?(Prism::StringNode) ? :string : :other
        shapes << [method.name == :initialize ? :init : :method, at.zero? ? :after : :before, rhs].join("_")
      elsif writes.any?
        shapes << :other_write
      else
        shapes << [at.positive? ? :prefix : nil, at < body.body.size - 1 ? :suffix : nil].compact.join("_").then { |s| s.empty? ? :alone : s }
      end
    end
    shapes.tally
  end
end

ConstructorParent.run(ARGV) { SuperWrite.count(_1) } if $PROGRAM_NAME == __FILE__
