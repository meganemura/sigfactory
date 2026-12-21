# frozen_string_literal: true

require "active_record"
require "prism"
require_relative "../lean/selector_replay"

# Accept one successful create under a chain of unbranched scopes.
# The input here is fixture source only. No source is evaluated.
def chain(source)
  tree = Prism.parse(source)
  return unless tree.success?
  body = tree.value.statements
  scopes = []
  loop do
    return unless body.is_a?(Prism::StatementsNode) && body.body.one?
    call = body.body.first
    return unless call.is_a?(Prism::CallNode) && call.call_operator == "."
    return unless call.receiver.is_a?(Prism::ConstantReadNode)
    owner = call.receiver.name.to_s
    return unless owner.match?(/\A[A-Z][a-zA-Z0-9_]*\z/)
    if call.name == :create! && !call.block && !call.arguments
      return %(⟨"#{owner}.create!", [#{scopes.join(",")}]⟩)
    end
    return unless call.name == :transaction && call.block.is_a?(Prism::BlockNode) && !call.block.parameters
    options = {}
    if call.arguments
      args = call.arguments.arguments
      return unless args.one? && args.first.is_a?(Prism::KeywordHashNode)
      args.first.elements.each do |pair|
        return unless pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode)
        key = pair.key.unescaped
        return unless %w[requires_new joinable].include?(key) && !options.key?(key)
        return unless [Prism::TrueNode, Prism::FalseNode].include?(pair.value.class)
        options[key] = pair.value.is_a?(Prism::TrueNode)
      end
    end
    scopes << %(( "#{owner}.transaction", ⟨#{scopes.size}, #{options.fetch("requires_new", false)}, #{options.fetch("joinable", true)}⟩))
    body = call.block.body
  end
end

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Base.connection.create_table(:receipts) { |t| t.string :name }
class Receipt < ActiveRecord::Base
  EVENTS = []
  after_create_commit { EVENTS << :created }
end

ActiveRecordBase = ActiveRecord::Base
lines = ["import ReceiptFlow", "open Sigfactory.ReceiptClaim.Boundary"]
paths = {}
[true, false].repeated_permutation(3) do |parent, fresh, child|
  source = "Receipt.transaction(joinable: #{parent}) { ActiveRecordBase.transaction(" \
           "requires_new: #{fresh}, joinable: #{child}) { Receipt.create! } }"
  term = chain(source) or raise "unsupported fixture"
  Receipt::EVENTS.clear
  flags = []
  Receipt.transaction(joinable: parent) do
    ActiveRecordBase.transaction(requires_new: fresh, joinable: child) do
      Receipt.create!
      flags << Receipt::EVENTS.any?
    end
    flags << Receipt::EVENTS.any?
  end
  flags << Receipt::EVENTS.any?
  lines << "#guard samples (fun _ => false) false ((#{term} : Chain).scopes.map Prod.snd) == #{flags}"
  paths[term] = flags
end
paths.to_a.combination(2) do |(a, left), (b, right)|
  lines << "#guard sourceCheck #{a} #{b} (some [0,1,2]) (some [0,1,2]) == some #{left != right}"
end
base = "Receipt.transaction { Receipt.create! }"
[base.sub("Receipt.", "Other."), base.sub("Receipt.create!", "Other.create!"),
 "Receipt.transaction { #{base} }"].each do |edit|
  lines << "#guard sourceCheck #{chain(base)} #{chain(edit)} (some [0]) (some [0]) == none"
end
["Receipt&.transaction { Receipt.create! }", "Receipt.transaction(joinable: flag) { Receipt.create! }",
 "Receipt.transaction { a; Receipt.create! }", "Receipt.transaction { Receipt.create!(name: 'a') }",
 "Receipt.transaction(**opts) { Receipt.create! }"].each { |src| raise if chain(src) }
repeated = chain("Receipt.transaction { #{base} }")
lines << "#guard sourceCheck #{repeated} #{repeated} (some [0]) (some [0]) == none"
SelectorReplay.verify(lines)
puts "#{paths.size} option combinations, #{lines.length - 2 - paths.size} comparisons"
