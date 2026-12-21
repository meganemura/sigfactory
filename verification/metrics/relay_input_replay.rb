# frozen_string_literal: true

# Run with -I pointing to the experimental joint implementation's lib.
require "sigfactory/yield_inputs"
require "sigfactory/results"
require "sigfactory/parameters"
require_relative "../lean/selector_replay"

rule = Sigfactory::YieldInputs
results = Sigfactory::Results
lines = ["import RelayWithdrawal", "open Withdrawal Sigfactory.RelayWithdrawal"]
ARGV.each_with_index do |root, index|
  texts = Dir.glob(File.join(root, "{app,lib}/**/*.rb")).to_h { |f| [f, File.read(f)] }
  raise "empty manifest" if texts.empty?
  sites = rule.scan(texts)
  blocks = rule.block_sites(texts, sites)
  # Opaque local IDs only. Exercise omissions, without asserting these calls hit.
  if sites.one? && blocks.size.between?(1, 16)
    ids = blocks.sort.each_index.map { |i| %Q("k#{i}") }
    lines << <<~LEAN
      def corpus#{index} : Evidence where
        needs := fun k => if k == "relay" then [#{ids.join(",")}] else []
        rank := fun k => if k == "relay" then 1 else 0
        valid := fun _ => true
    LEAN
    [nil, *ids].each do |missing|
      kept = ids.reject { _1 == missing }
      lines << %Q(#guard (run (graph corpus#{index}) ["relay",#{kept.join(",")}]).contains "relay" == #{missing.nil?})
    end
  end
  puts "Corpus #{index}: #{sites.size} wrapper shapes, #{blocks.size} literal caller keys"
end

path = "relay.rb"
source = <<~RUBY
  def forward(http, req); http.request(req) { |r| yield r }; end
  forward(a, b) { |r| consume(r) }
  forward(c, d) { |r| consume(r) }
RUBY
texts = {path => source}
sites = rule.scan(texts)
blocks = rule.block_sites(texts, sites)
raise unless blocks.size == 2
target = "::Forwarder#forward"
row = results::Result.new(path: path, line: 1, owner: "::Forwarder", name: "forward",
  singleton: false, body: "untyped", body_text: nil, returns: [])
producer = Sigfactory::Parameters::Call.new(path: path, line: 1, name: "request", kind: "typed",
  receiver: "lvar", receiver_type: "::Net::HTTP", reached: ["::Net::HTTP#request"],
  arguments: [], keywords: {}, spread: nil)
first, second = blocks.sort.map do |file, line, name|
  producer.with(path: file, line: line, name: name, receiver_type: "::Forwarder", reached: [target])
end

original = nil
[[first, second], [first], [first, second.with(kind: "error", reached: [])],
 [first, second, second]].each_with_index do |uses, i|
  inputs = rule.decide(sites, [row], [producer, *uses], blocks)
  current = results::NONE.with(block_inputs: inputs)
  original ||= current
  raise unless results.settled?(original, current) == (i != 3)
  raise unless original.block_inputs[target] == "::Net::HTTPResponse"

  # Conservative fixture. Every same-name literal block must resolve here.
  # Dispatch and library semantics are outside this structural check.
  needs = blocks.sort.map { |_, line, _| %Q("site#{Integer(line)}") }
  present = blocks.sort.zip(needs).filter_map do |key, id|
    matches = uses.select { |c| [c.path, c.line, c.name] == key }
    id if matches.one? && matches.first.kind == "typed" && matches.first.reached == [target]
  end
  pool = ['"relay"', *present]
  lines << <<~LEAN
    def evidence#{i} : Evidence where
      needs := fun k => if k == "relay" then [#{needs.join(",")}] else []
      rank := fun k => if k == "relay" then 1 else 0
      valid := fun _ => true
    #guard run (graph evidence#{i}) [#{pool.join(",")}] == [#{(i.zero? ? pool : present).join(",")}]
  LEAN
end
SelectorReplay.verify(lines)
puts "Four caller inventories checked"
