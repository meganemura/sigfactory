# frozen_string_literal: true

require_relative "batch_menu"

module BatchCaller
  extend self

  def plain?(node)
    node.is_a?(Prism::CallNode) && node.call_operator == "." && !node.arguments && !node.block
  end

  def observation(node)
    return unless plain?(node) && plain?(node.receiver) && node.receiver.name == :rows

    call = node.receiver.receiver
    return unless call.is_a?(Prism::CallNode) && call.name == :insert_all && !call.block
    return unless call.call_operator == "." && call.receiver.is_a?(Prism::ConstantReadNode)
    args = call.arguments&.arguments
    return unless args&.size == 2 && args.last.is_a?(Prism::KeywordHashNode)
    return unless args.last.slice == "returning: [:id]"

    kind = {length: :length, size: :length, first: :first}[node.name]
    [kind, "#{call.receiver.slice}.insert_all(#{args.first.slice})"] if kind
  end

  def parse(source)
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?

    observation(tree.value.statements.body.first)
  end

  def compare(left, right, actions)
    kind, x = parse(left)
    other, y = parse(right)
    return :unsupported unless kind && kind == other

    BatchMenu.search(x, y, actions, observer: kind)
  end

  def census(root)
    files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
    raise "empty manifest" if files.empty?
    calls = reads = nonfinal = final = 0
    files.each do |file|
      result = Prism.parse_file(file)
      raise unless result.success?
      nodes = [result.value]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        if node.is_a?(Prism::StatementsNode)
          node.body.each_with_index do |child, i|
            next unless child.is_a?(Prism::CallNode) && child.name == :insert_all
            if i == node.body.size - 1
              final += 1
            else
              nonfinal += 1
            end
          end
        end
        calls += 1 if node.is_a?(Prism::CallNode) && node.name == :insert_all
        reads += 1 if observation(node)
      end
    end
    {files: files.size, insert_all: calls, direct_reads: reads, final: final, nonfinal: nonfinal}
  end
end

ARGV.each { |root| p BatchCaller.census(root) } if $PROGRAM_NAME == __FILE__
