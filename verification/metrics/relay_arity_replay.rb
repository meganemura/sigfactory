# frozen_string_literal: true

require "sigfactory/yield_inputs"
require_relative "../lean/selector_replay"

rule = Sigfactory::YieldInputs
lines = ["import RelayArity", "open Sigfactory.RelayArity"]
ARGV.each_with_index do |root, i|
  texts = Dir.glob(File.join(root, "{app,lib}/**/*.rb")).to_h { |f| [f, File.read(f)] }
  raise "empty manifest" if texts.empty?
  sites = rule.scan(texts)
  next if sites.empty?
  raise "expected one wrapper" unless sites.one?
  blocks = rule.block_sites(texts, sites)
  nodes = texts.flat_map do |path, text|
    parsed = Prism.parse(text)
    raise unless parsed.success?
    queue = [parsed.value]
    queue.each { |node| queue.concat(node.compact_child_nodes) }
    queue.map { |node| [path, node] }
  end
  defs = nodes.filter_map do |path, n|
    n if n.is_a?(Prism::DefNode) && sites[[path, n.location.start_line]]&.first == n.name.to_s
  end
  raise unless defs.one?
  params = defs.first.parameters
  raise unless params.compact_child_nodes.map(&:type) ==
    %i[required_parameter_node required_parameter_node required_keyword_parameter_node]
  keyword = params.keywords.first.name
  shapes = nodes.filter_map do |path, n|
    next unless n.is_a?(Prism::CallNode) && blocks.include?([path, n.location.start_line, n.name.to_s])
    args = Array(n.arguments&.arguments).dup
    kw = args.pop if args.last.is_a?(Prism::KeywordHashNode)
    raise if args.any? { %i[splat_node forwarding_arguments_node keyword_hash_node].include?(_1.type) }
    if kw
      pair = kw.elements.first
      raise unless kw.elements.one? && pair.is_a?(Prism::AssocNode) &&
        pair.key.is_a?(Prism::SymbolNode) && pair.key.unescaped == keyword.to_s
    end
    [args.size, !kw.nil?]
  end
  raise unless shapes.size == blocks.size && shapes.any?
  shapes.each do |count, keyed|
    expected = count != 2 || !keyed
    shape = "⟨#{count}, #{keyed ? '[1]' : '[]'}⟩"
    lines << "#guard covered [.req,.req,.keyreq 1] [⟨some #{shape}, false⟩] == #{expected}"
  end
  puts "Corpus #{i}: #{shapes.tally}"
end
raise "no observations" if lines.size == 2
SelectorReplay.verify(lines)
