# frozen_string_literal: true

require "prism"

module KeywordReceiver
  module_function

  def scan(node, counts, &visit)
    if node.is_a?(Prism::CallNode)
      read = node.receiver
      if read.is_a?(Prism::CallNode) && read.name == :[] &&
         read.receiver.is_a?(Prism::LocalVariableReadNode) &&
         read.arguments&.arguments&.first.is_a?(Prism::SymbolNode)
        kind = if read.block || read.safe_navigation? || read.arguments.arguments.size != 1
                 :unsupported
               elsif node.safe_navigation?
                 :safe
               else
                 :ordinary
               end
        counts[[kind, !!node.arguments, !!node.block]] += 1
        visit&.call(node, kind)
      end
    end
    node.compact_child_nodes.each { |child| scan(child, counts, &visit) }
  end
end

if $PROGRAM_NAME == __FILE__
  counts = Hash.new(0)
  files = ARGV.flat_map { |root| Dir.glob("#{root}/{app,lib}/**/*.rb") }
  abort "No inputs" if files.empty?
  files.each do |file|
    parsed = Prism.parse_file(file)
    raise file unless parsed.success?

    KeywordReceiver.scan(parsed.value, counts)
  end
  p [files.size, counts]
end
