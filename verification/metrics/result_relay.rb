# frozen_string_literal: true

require_relative "result_context"

# Syntax inventory only. Matching a selector never constructs a Lookup proof.
module ResultRelay
  extend self

  def inventory(files)
    names = []
    sites = []
    files.each do |file|
      tree = Prism.parse_file(file)
      raise "parse failure" unless tree.success?
      stack = [[tree.value, []]]
      until stack.empty?
        node, parents = stack.pop
        case node
        when Prism::CallNode
          sites << [node.name, ResultContext.trace(node, parents)&.last || :unknown]
          if node.name == :insert_all && sites.last.last == :method
            names << parents.reverse.find { |p| p.is_a?(Prism::DefNode) }.name
          end
        when Prism::SymbolNode
          parent = parents[-2]
          registration = parents.last.is_a?(Prism::ArgumentsNode) &&
            parent.is_a?(Prism::CallNode) && parent.name == :after_create
          sites << [node.unescaped.to_sym, registration ? :after_create_symbol : :symbol]
        end
        node.compact_child_nodes.each { |c| stack << [c, parents + [node]] }
      end
    end
    {tails: names.size, candidates: sites.filter_map { |name, use| use if names.include?(name) }.tally}
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
    raise "empty manifest" if files.empty?
    p ResultRelay.inventory(files)
  end
end
