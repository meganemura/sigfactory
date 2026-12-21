# frozen_string_literal: true

require_relative "keyword_alias_ast"
require_relative "../lean/selector_replay"

def project(body)
  source = "def pass(h); #{body}; end"
  parsed = Prism.parse(source)
  raise source unless parsed.success?

  KeywordAliasAst.lower(parsed.value.statements.body.first, :send_on, :x)
end

lines = ["import KeywordAliasAst", "open Sigfactory.KeywordTransfer"]
count = 0
["", "a = h", "a = h; b = a"].each_with_index do |copies, i|
  names = %w[h a b].take(i + 1)
  names.product(names, ["clear", "delete(:x)", "delete(:y)"]).each do |receiver, forwarded, op|
    body = "#{copies}; #{receiver}.#{op}; send_on(#{forwarded})"
    term = project(body) or raise body
    # Only the fixed snippets constructed above are executed.
    klass = Class.new do
      def send_on(hash) = hash.fetch(:x, nil)
    end
    klass.class_eval("def pass(h); #{body}; end")
    ok = klass.new.pass({ x: "ok", y: 1 }) == "ok"
    lines << "#guard (#{term}).map (keeps id [1] (some 1)) == some #{ok}"
    count += 1
  end
end
["h = {}", "a = h.dup", "h.delete(k)", "h.delete(:x) {}", "h&.clear",
 "h.clear if flag", "unknown(h)", "h[:x] = 1", "return h"].each do |expr|
  raise expr if project("#{expr}; send_on(h)")
end
lines << "#guard (Sigfactory.KeywordAliasAst.lower 1 0 [0] [] [.copy 1 2]).isNone"
SelectorReplay.verify(lines)
puts "#{count} alias cases, nine syntax refusals and one unbound local passed"
