# frozen_string_literal: true

require "prism"
require "ripper"
require_relative "../lean/selector_replay"

# Independent lexical witness for one literal spelling. Never execute inputs.
def extract(text, id)
  parsed = Prism.parse(text)
  raise "invalid source" unless parsed.success?
  starts = [0]
  text.each_line { |line| starts << starts.last + line.bytesize }
  tokens = Ripper.lex(text).filter_map do |(line, col), kind, token, _|
    [id, starts.fetch(line - 1) + col] if kind == :on_ident && token == "public_send"
  end
  calls = []
  nodes = [parsed.value]
  until nodes.empty?
    node = nodes.pop
    nodes.concat(node.compact_child_nodes)
    next unless node.is_a?(Prism::CallNode) && node.name == :public_send
    calls << [id, node.message_loc.start_offset]
  end
  [tokens.sort, calls.sort]
end

def guard(tokens, calls, expected)
  # Unknown lookup and selector. This is site reconciliation only.
  sites = tokens.map { |file, pos| "(#{file},#{pos})" }
  rows = calls.map { |file, pos| "((#{file},#{pos}), some ⟨none,none,[]⟩)" }
  "#guard audit [#{sites.join(',')}] [#{rows.join(',')}] == #{expected}"
end

lines = ["import CallerInventory", "open Sigfactory.CallerInventory"]
tokens, calls = extract("x = '雪'; x.public_send(:first); x.public_send(:last)", 0)
raise unless tokens.size == 2 && calls == tokens
lines << guard(tokens, calls, true)
lines << guard(tokens, calls.drop(1), false)
lines << guard(tokens, calls.reverse, false)
lines << guard(tokens * 2, calls * 2, false)
lines << guard(*extract("xs.map(&:public_send)", 0), false)
lines << "#guard !audit [(0,0)] [((0,0), none)]"
raise unless extract('x.send("public_send", :first)', 0) == [[], []]

ARGV.each_with_index do |root, i|
  files = Dir.glob(File.join(root, "{app,lib}/**/*.rb")).sort
  raise "empty manifest" if files.empty?
  tokens = []
  calls = []
  files.each_with_index do |file, j|
    lex, ast = extract(File.read(file), j)
    tokens.concat(lex)
    calls.concat(ast)
  end
  lines << guard(tokens, calls, tokens == calls)
  puts "Corpus #{i}: files=#{files.length} lexical=#{tokens.length} direct=#{calls.length} unmatched=#{(tokens - calls).size}/#{(calls - tokens).size}"
end
SelectorReplay.verify(lines)
