# frozen_string_literal: true

require "ripper"
require "prism"

module ReceiverSites
  extend self

  def ripper(source)
    tree = Ripper.sexp(source) or raise "Ripper parse failed"
    queue = [tree]
    queue.each { |node| queue.concat(node.grep(Array)) }
    queue.filter_map do |node|
      next unless node.first == :method_add_block
      call = node[1]
      call = call[1] if call.first == :method_add_arg && call[2] == [:arg_paren, nil]
      next unless call.first == :call && call[3].is_a?(Array) && call[3][1] == "each"
      ref = call[1]
      next unless ref.first == :var_ref && ref[1].first == :@ident
      [ref[1][2], call[3][2]]
    end.sort
  end

  def position(node)
    [node.receiver.location, node.message_loc].map { |loc| [loc.start_line, loc.start_column] }
  end

  def prism(tree)
    queue = [tree]
    queue.each { |node| queue.concat(node.compact_child_nodes) }
    queue.filter_map do |node|
      next unless node.is_a?(Prism::CallNode) && node.name == :each && !node.arguments
      next unless node.receiver.is_a?(Prism::LocalVariableReadNode) && node.block.is_a?(Prism::BlockNode)
      position(node)
    end.sort
  end

  # Syntactic hints only. Nested writes can change the actual value.
  def origin(method, input, writes)
    return :multiple_assignments if writes.size > 1
    return writes.first.value.type if writes.one?

    parameter = method.parameters&.compact_child_nodes&.find do |node|
      node.respond_to?(:name) && node.name == input.name
    end
    parameter&.type || :no_direct_source
  end

  def audit(source, tree)
    expected = ripper(source)
    actual = prism(tree)
    raise "local each site mismatch Ripper=#{expected.size} Prism=#{actual.size}" unless expected == actual
    raise "duplicate each site" unless expected.uniq == expected
    expected.to_h { |site| [site, :outside_direct_method_statements] }
  end
end
