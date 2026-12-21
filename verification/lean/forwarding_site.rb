# frozen_string_literal: true

require "prism"

# Local syntax evidence only. Surrounding guards, super and callbacks
# remain independent routes. No application files are executed.
module ForwardingSite
  extend self

  def nodes(root)
    pending = [root]
    until pending.empty?
      node = pending.pop
      yield node
      next if node != root && node.is_a?(Prism::DefNode)
      pending.concat(node.compact_child_nodes)
    end
  end

  def simple?(call, name)
    call.is_a?(Prism::CallNode) && call.name == name && !call.receiver && !call.arguments
  end

  def classify(method)
    p = method.parameters
    return :parameters unless p&.keyword_rest.is_a?(Prism::ForwardingParameterNode) &&
      p.requireds.one? && p.requireds.first.is_a?(Prism::RequiredParameterNode) &&
      p.optionals.empty? && !p.rest && p.posts.empty? && p.keywords.empty? && !p.block
    sites = []
    nodes(method) do |node|
      next unless simple?(node, :scoping)
      block = node.block
      next unless block.is_a?(Prism::BlockNode) && !block.parameters
      next unless block.body.is_a?(Prism::StatementsNode) && block.body.body.one?
      call = block.body.body.first
      next unless call.is_a?(Prism::CallNode) && call.name == :public_send && !call.block &&
        !call.safe_navigation? && simple?(call.receiver, :model) && !call.receiver.block
      args = call.arguments&.arguments
      next unless args&.size == 2 && args.last.is_a?(Prism::ForwardingArgumentsNode)
      first = args.first
      next unless first.is_a?(Prism::LocalVariableReadNode) && first.depth == 1 &&
        first.name == p.requireds.first.name
      sites << call
    end
    sites.one? ? :scoped_dots : :unsupported_body
  end

  # Only certify this local site. Never convert an unsupported site
  # into a negative result, or assume the selector local is unchanged.
  def packet(source, n, keys)
    raise ArgumentError unless scan(source) == [:scoped_dots]
    raise ArgumentError unless n.is_a?(Integer) && n >= 0 &&
      keys.all? { |key| key.match?(/\A[a-z_][a-z0-9_]*\z/) }
    "⟨#{Array.new(n, 1).inspect}, #{keys.inspect}⟩"
  end

  def scan(source)
    parsed = Prism.parse(source)
    raise ArgumentError, "incomplete parse" unless parsed.success?
    pending = [parsed.value]
    rows = []
    until pending.empty?
      node = pending.pop
      rows << classify(node) if node.is_a?(Prism::DefNode) && node.name == :method_missing
      pending.concat(node.compact_child_nodes)
    end
    rows
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each do |root|
    files = File.file?(root) ? [root] : Dir.glob("{app,lib}/**/*.rb", base: root).map { File.join(root, _1) }
    abort "no Ruby files" if files.empty?
    p [files.size, files.flat_map { ForwardingSite.scan(File.binread(_1)) }.tally]
  end
end
