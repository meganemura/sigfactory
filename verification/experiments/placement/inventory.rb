# frozen_string_literal: true

# Count changes in the reader itself. Keep output aggregate. The last two
# controls are syntax counts, not changes to delivered types.
require "sigfactory"
require "json"

totals = Hash.new(0)
paths = Dir["{app,lib}/**/*.rb"].sort
abort "empty input" if paths.empty?
paths.each do |path|
  text = Sigfactory::Inputs.text(path)
  rows = Sigfactory::PlacedArguments.of(text)
  pending = [Sigfactory::Trees.parse(text).value]
  readers = Set.new
  writes = Set.new
  while (node = pending.pop)
    pending.concat(node.compact_child_nodes)
    case node
    when Prism::CallNode
      list = node.arguments&.arguments || []
      if node.name == :attr_reader
        list.grep(Prism::SymbolNode).each { readers << "@#{_1.unescaped}" }
      end
      last = list.last
      next unless last.is_a?(Prism::KeywordHashNode)
      parts = last.elements
      next unless parts.any?(Prism::AssocSplatNode)
      totals["keyword splat"] += 1
      placed = rows.fetch([node.location.start_line, node.name.to_s])
      totals["stable names"] += placed.keywords.size
      parts.each_with_index do |part, i|
        next unless part.is_a?(Prism::AssocNode) && part.key.is_a?(Prism::SymbolNode)
        later = parts.drop(i + 1).grep(Prism::AssocSplatNode)
        next if later.empty?
        value = later.last.value
        form = if value.is_a?(Prism::HashNode)
                 value.elements.empty? ? "empty" : "occupied"
               else
                 "unknown"
               end
        totals[form] += 1
        totals["stable #{form}"] += 1 if placed.keywords.include?(part.key.unescaped)
      end
    when Prism::InstanceVariableWriteNode
      writes << node.name.to_s if node.value.is_a?(Prism::LocalVariableReadNode)
    when Prism::DefNode
      body = node.body
      next unless body.is_a?(Prism::StatementsNode)
      last = body.body.last
      next unless last.is_a?(Prism::IfNode) && last.subsequent
      totals["append before branch"] += 1 if body.body.any? { _1.is_a?(Prism::CallNode) && _1.name == :<< }
    end
  end
  totals["reader and local write in file"] += (readers & writes).size
end
puts JSON.generate(totals)
