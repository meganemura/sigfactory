# frozen_string_literal: true

require_relative "keyword_read"

# Syntactic reads only. A binding ID represents a name at a distance
# outside this block, never a proven object identity.
module KeywordCaptures
  module_function

  def uses(block)
    stack = block.compact_child_nodes.map { |n| [n, 0] }
    rows = []
    until stack.empty?
      node, nested = stack.pop
      case node
      when Prism::DefNode, Prism::ModuleNode, Prism::ClassNode, Prism::SingletonClassNode
        return nil
      when Prism::BlockNode, Prism::LambdaNode
        nested += 1
      when Prism::LocalVariableReadNode
        rows << [nested, node.depth, node.name]
      end
      node.compact_child_nodes.each { |child| stack << [child, nested] }
    end
    rows
  end

  def captures(block)
    uses(block)&.filter_map { |n, depth, name| [name, depth - n] if depth > n }&.uniq
  end

  def inventory(root)
    counts = Hash.new(0)
    paths = Dir.glob(File.join(root, "{app,lib}", "**", "*.rb"))
    raise "empty inventory" if paths.empty?
    paths.each do |file|
      parsed = Prism.parse_file(file)
      raise "parse failure" unless parsed.success?
      parsed.value.breadth_first_search do |node|
        if node.is_a?(Prism::BlockNode)
          found = captures(node)
          counts[found.nil? ? :unsupported : (found.empty? ? :no_outer_read : :outer_read)] += 1
        end
        false
      end
    end
    p [File.basename(root), paths.size, counts]
  end

  def audit(file)
    blocks = KeywordHash.definitions(file).filter_map do |_, _, method|
      next unless KeywordRead.first_key(method)
      block = method.body.body.first.block
      next unless block.is_a?(Prism::BlockNode)
      name = method.parameters.requireds.first.name
      captures(block)&.include?([name, 1])
    end
    p eligible: blocks.size, captures_hash: blocks.count(true)
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each { |path| File.directory?(path) ? KeywordCaptures.inventory(path) : KeywordCaptures.audit(path) }
end
