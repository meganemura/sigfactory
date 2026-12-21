# frozen_string_literal: true

require_relative "constructor_parent"

# Counts syntactic sites only. A same-name definition is not a lookup hit.
module PublicRoutes
  def self.count(sources)
    nodes = ConstructorParent.walk(sources.map do |source|
      parsed = Prism.parse(source)
      raise "parse failed" unless parsed.success?
      parsed.value
    end)
    defs = nodes.grep(Prism::DefNode)
    names = defs.map { _1.name.to_s }.tally
    calls = nodes.grep(Prism::CallNode).select { _1.name == :public_send }
    shapes = calls.map do |call|
      first = call.arguments&.arguments&.first
      receiver = call.receiver&.type || :implicit
      selector = case first
      when Prism::StringNode, Prism::SymbolNode
        "literal_defs_#{names.fetch(first.unescaped, 0)}"
      else
        first&.type || :absent
      end
      "#{receiver}/#{selector}"
    end
    {sites: calls.size, shapes: shapes.tally, handler_defs: names.fetch("method_missing", 0),
     primitive_defs: names.fetch("public_send", 0)}
  end
end

ConstructorParent.run(ARGV) { PublicRoutes.count(_1) } if $PROGRAM_NAME == __FILE__
