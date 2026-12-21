# frozen_string_literal: true

require_relative "keyword_receiver"

module KeywordLiterals
  module_function

  def mode(node)
    return :symbol if node.is_a?(Prism::SymbolNode)
    return :other unless node.is_a?(Prism::StringNode)
    return :frozen if node.frozen?
    return :mutable if node.mutable?

    :unspecified
  end
end

if $PROGRAM_NAME == __FILE__
  groups = Hash.new(0)
  files = ARGV.flat_map { |root| Dir.glob("#{root}/{app,lib}/**/*.rb") }
  abort "No inputs" if files.empty?
  files.each do |file|
    parsed = Prism.parse_file(file)
    raise file unless parsed.success?

    KeywordReceiver.scan(parsed.value, Hash.new(0)) do |node, kind|
      next if kind == :unsupported || !node.arguments

      groups[node.arguments.arguments.map { |arg| KeywordLiterals.mode(arg) }] += 1
    end
  end
  p [files.size, groups]
end
