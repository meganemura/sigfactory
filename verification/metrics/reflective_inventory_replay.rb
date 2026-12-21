# frozen_string_literal: true

require "prism"
require "json"
require_relative "../lean/selector_replay"

def spelling(call)
  return [] if call.block || call.safe_navigation?
  names = []
  (call.arguments&.arguments || []).each do |arg|
    return names unless arg.is_a?(Prism::StringNode) || arg.is_a?(Prism::SymbolNode)
    token = arg.unescaped
    return names unless token.ascii_only? && token.match?(/\A[a-zA-Z_][a-zA-Z_0-9!?]*\z/)
    names << token
    break unless %w[send __send__].include?(token)
  end
  names
end

def candidate(names)
  return :unknown if names.empty? || %w[send __send__].include?(names.last)
  names.last == "public_send" ? :public : :other
end

lines = ["import CallerInventory", "open Sigfactory.CallerInventory"]
{
  'x.send("public_send", :first)' => :public,
  'x.__send__(:send, :public_send, :last)' => :public,
  'x.send("send", "__send__", "public_send", :first)' => :public,
  'x.send(:send, dynamic)' => :unknown,
  'x.send(*args)' => :unknown,
  'x.send("public_#{name}")' => :unknown,
  'x.send(:first, :public_send)' => :other,
  'x.send(:send)' => :unknown,
  'x&.send(:public_send)' => :unknown
}.each do |src, expected|
  names = spelling(Prism.parse(src).value.statements.body.first)
  raise "unexpected candidate" unless candidate(names) == expected
  hops = names.map { |s| "⟨some #{s.to_json}, 1, [some (.body 1)]⟩" }
  answer = {unknown: "none", public: "some true", other: "some false"}.fetch(expected)
  lines << "#guard reachesPublic [#{hops.join(",")}] == #{answer}"
  names.each_index do |i|
    changed = hops.dup
    changed[i] = "⟨some #{names[i].to_json}, 1, [some (.body 2)]⟩"
    lines << "#guard reachesPublic [#{changed.join(",")}] == none"
  end
end

ARGV.each_with_index do |root, i|
  counts = Hash.new(0)
  files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
  raise "empty manifest" if files.empty?
  files.each do |file|
    tree = Prism.parse_file(file)
    raise "invalid source" unless tree.success?
    stack = [tree.value]
    until stack.empty?
      node = stack.pop
      stack.concat(node.compact_child_nodes)
      next unless node.is_a?(Prism::CallNode) && %i[send __send__].include?(node.name)
      names = spelling(node)
      kind = candidate(names)
      counts[kind] += 1
      next unless kind == :unknown
      reason = if node.block
                 :block
               elsif node.safe_navigation?
                 :safe_navigation
               else
                 node.arguments&.arguments&.at(names.length)&.type || :absent
               end
      counts[reason] += 1
    end
  end
  puts "Corpus #{i}: files=#{files.size} public=#{counts[:public]} other=#{counts[:other]} unknown=#{counts[:unknown]} reasons=#{counts.except(:public, :other, :unknown)}"
end
SelectorReplay.verify(lines)
puts "#{lines.length - 2} conditional checks"
