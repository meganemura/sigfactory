# frozen_string_literal: true

require "prism"
require_relative "receiver_tokens"
require_relative "receiver_sites"
require_relative "../lean/selector_replay"

# Candidate discovery, not a proof of dispatch, aliasing or collection stability.
def nodes(root)
  work = [root]
  work.each { |node| work.concat(node.compact_child_nodes) }
end

# Screen explicit local uses from allocation through the end of each.
# Unknown dispatch, ObjectSpace and external access to bindings remain
# independent obligations even when every lexical read is accounted for.
def frame_status(statements, allocation, call, pushes)
  receiver = call.receiver
  slice = statements[statements.index(allocation)..statements.index(call)]
  allowed = [receiver]
  slice[1...-1].each do |stmt|
    body = stmt.is_a?(Prism::IfNode) ? stmt.statements&.body : [stmt]
    Array(body).each do |candidate|
      next unless candidate.is_a?(Prism::CallNode) && candidate.name == :push
      next unless !candidate.block && candidate.call_operator == "."
      ref = candidate.receiver
      next unless ref.is_a?(Prism::LocalVariableReadNode) && ref.name == receiver.name && ref.depth.zero?
      args = candidate.arguments&.arguments
      next unless args&.one? && args.first.is_a?(Prism::KeywordHashNode)
      next unless args.first.elements.all? { |e| e.is_a?(Prism::AssocNode) }
      pushes << args.first
      allowed << ref
    end
  end
  slice.each do |stmt|
    nodes(stmt).each do |n|
      return :reflection if n.is_a?(Prism::CallNode) && %i[binding eval local_variable_get local_variable_set].include?(n.name)
      next if n.is_a?(Prism::CallNode) # selector spelling is not a local read
      next unless n.respond_to?(:name) && n.name == receiver.name
      next if n.equal?(allocation) || allowed.include?(n)
      return :unresolved_use
    end
  end
  allowed.one? ? :only_each : :hash_push
end

def guarded_arrays(source, audit: nil)
  tree = Prism.parse(source)
  raise "invalid source" unless tree.success?
  sites = ReceiverSites.audit(source, tree.value) if audit
  audit << sites if audit
  nodes(tree.value).grep(Prism::DefNode).flat_map do |method|
    next [] unless method.body.is_a?(Prism::StatementsNode)
    statements = method.body.body
    statements.each_with_index.filter_map do |call, index|
      next unless call.is_a?(Prism::CallNode) && call.name == :each && !call.arguments
      input = call.receiver
      next unless input.is_a?(Prism::LocalVariableReadNode) && input.depth.zero?
      next unless call.block.is_a?(Prism::BlockNode)
      site = ReceiverSites.position(call)
      sites.fetch(site) if audit
      writes = statements.take(index).grep(Prism::LocalVariableWriteNode).select { |n| n.name == input.name }
      if audit
        sites[site] = ReceiverSites.origin(method, input, writes)
      end
      next unless writes.one? && writes.first.value.is_a?(Prism::ArrayNode)
      sites[site] = :unsupported_elements if audit
      items = writes.first.value.elements
      next unless items.all? { |n| n.is_a?(Prism::SymbolNode) || n.is_a?(Prism::HashNode) }
      sites[site] = :block_shape if audit
      block = call.block
      next unless block.is_a?(Prism::BlockNode) && block.body.is_a?(Prism::StatementsNode)
      next unless block.parameters.is_a?(Prism::BlockParametersNode)
      params = block.parameters.parameters
      next unless params && params.requireds.one? && params.compact_child_nodes.size == 1
      param = params.requireds.first
      next unless param.is_a?(Prism::RequiredParameterNode)
      local = ->(n) { n.is_a?(Prism::LocalVariableReadNode) && n.depth.zero? && n.name == param.name }
      sites[site] = :no_guarded_send_pattern if audit
      match = block.body.body.grep(Prism::IfNode).any? do |branch|
        pred = branch.predicate
        next unless pred.is_a?(Prism::CallNode) && pred.name == :is_a? && local.call(pred.receiver)
        next unless pred.arguments&.arguments&.map(&:slice) == ["Symbol"] && branch.statements
        branch.statements.body.flat_map do |expr|
          expr.is_a?(Prism::CallNode) ? [expr, *expr.arguments&.arguments] : []
        end.any? do |send|
          send.is_a?(Prism::CallNode) && %i[send __send__].include?(send.name) &&
            local.call(send.arguments&.arguments&.first)
        end
      end
      next unless match
      refs = nodes(method.body).grep(Prism::LocalVariableReadNode).count { |n| n.name == input.name }
      pushes = []
      status = frame_status(statements, writes.first, call, pushes)
      sites[site] = status if audit
      if block_given? && %i[only_each hash_push].include?(status)
        # Offset tags are local to this source revision and site.
        tokens = ReceiverTokens.inventory(source, writes.first.location.start_offset, input.location.start_offset)
        extracted = [items, pushes].map do |group|
          group.map { |n| [n.is_a?(Prism::SymbolNode) ? :symbol : :hash, n.location.start_offset] }
        end
        raise "token mismatch" unless tokens == extracted
        yield items, pushes
      end
      [items.grep(Prism::SymbolNode).length, refs, status]
    end
  end
end

fixture = "def run; xs = [:a, {}, :b]; xs.each { |x| if x.is_a?(Symbol); send(x); end }; end"
raise unless guarded_arrays(fixture) == [[2, 1, :only_each]]
raise unless guarded_arrays(fixture.sub("Symbol", "String")).empty?
raise unless guarded_arrays(fixture.sub("send(x)", "send(other)")).empty?
raise unless guarded_arrays(fixture.sub(":a", "*unknown")).empty?

{
  "other.xs" => :only_each,
  "other.xs(xs)" => :unresolved_use,
  "xs.push(k: 1) if flag" => :hash_push,
  "alias_ref = xs" => :unresolved_use,
  "external(xs)" => :unresolved_use,
  "alias_ref = xs.push(k: 1)" => :unresolved_use,
  "xs.push(:new)" => :unresolved_use,
  "xs.push(**opts)" => :unresolved_use,
  "binding" => :reflection
}.each do |stmt, reason|
  raise "frame mismatch" unless guarded_arrays(fixture.sub("xs.each", "#{stmt}; xs.each")).first.last == reason
end

# Distinguish occurrences even if their Ruby classes coincide.
def inventory_checks(items, pushes)
  offsets = ->(nodes) { nodes.map { _1.location.start_offset + 1 } }
  initial = offsets.call(items)
  alternatives = offsets.call(pushes)
  tags = initial + alternatives
  raise "duplicate source tag" unless tags.uniq == tags
  symbols = offsets.call(items.grep(Prism::SymbolNode))
  keys = tags.map { |t| "(.#{symbols.include?(t) ? 'symbolTest' : 'hashTest'}, #{t})" }
  mapping = "(fun t => (if (#{symbols} : List Nat).contains t then .symbolTest else .hashTest, t))"
  [nil, *keys].map do |removed|
    inventory = keys.reject { _1 == removed }.join(",")
    "#guard coversTests [#{inventory}] #{mapping} #{initial} #{alternatives} == #{removed.nil?}"
  end
end

checks = []
two = fixture.sub("xs.each", "xs.push(k: 1) if flag; xs.push(k: 2) if other; xs.each")
guarded_arrays(two) { |xs, ps| checks.concat(inventory_checks(xs, ps)) }
raise unless checks.size == 6
guarded_arrays(two.sub("xs.each", "external(xs); xs.each")) { raise "escaped receiver" }

ARGV.each_with_index do |root, i|
  files = Dir.glob(File.join(root, "{app,lib}/**/*.rb"))
  raise "empty manifest" if files.empty?
  counts = []
  audit = []
  matches = files.flat_map do |file|
    guarded_arrays(File.read(file), audit: audit) do |xs, ps|
      counts << [xs.size, ps.size]
      checks.concat(inventory_checks(xs, ps))
    end
  end
  puts "Corpus #{i}: #{audit.flat_map(&:values).tally}"
  puts "Corpus #{i}: #{audit.sum(&:size)} local each blocks in #{audit.size} files"
  puts "Corpus #{i}: [initial, possible push] #{counts.tally}"
  puts "Corpus #{i}: [symbols, receiver reads, use screen] #{matches.tally}"
end

lines = ["import EachSelector", "open Sigfactory.EachSelector Sigfactory.YieldSource"]
[false, true].each do |append|
  xs = [:first, {}, :last]
  snapshots = []
  yielded = []
  xs.each do |x|
    snapshots << xs.map { |v| v.is_a?(Symbol) ? "some #{v.to_s.dump}" : "none" }
    yielded << x.to_s if x.is_a?(Symbol)
    xs << :new if append && x == :first
  end
  rows = snapshots.map { |s| "[#{s.join(",")}]" }
  lines << "#guard names (scan 0 [#{rows.join(",")}]) == #{yielded.inspect}"
  raise unless yielded.include?("new") == append
end

lines << 'def decode : Nat → Value | 1 => some "first" | 2 => some "last" | 3 => some "new" | _ => none'
tags = ->(xs) { xs.map { |v| {first: 1, last: 2, new: 3, nil => 0}.fetch(v) } }
ops = {
  ".push 3" => ->(xs) { xs << :new },
  ".push 1" => ->(xs) { xs << :first },
  ".put 4 2" => ->(xs) { xs[4] = :last },
  ".put 0 3" => ->(xs) { xs[0] = :new },
  ".shift" => ->(xs) { xs.shift },
  ".clear" => ->(xs) { xs.clear }
}
results = Hash.new(0)
[true, false].product(ops.keys, ops.keys).each do |same, first, second|
  xs = [:first, :last]
  target = same ? xs : xs.dup
  states = [tags.call(xs)]
  events = []
  reads = []
  seen = []
  xs.each do |item|
    reads << tags.call(xs)
    seen << item
    next unless seen.one?
    [first, second].each do |op|
      events << "(#{target.equal?(xs) ? 1 : 2}, #{op})"
      ops.fetch(op).call(target)
      states << tags.call(xs)
    end
  end
  valid = states.none? { |s| s.include?(3) }
  raise if valid && seen.include?(:new)
  results[[same, valid]] += 1
  trace = "1 [1,2] [#{events.join(",")}]"
  lines << "#guard Sigfactory.ArrayWrites.snapshots #{trace} == #{states}"
  lines << "#guard Sigfactory.ArrayWrites.check (allowed decode [1,2]) #{trace} == #{valid}"
  lines << "#guard scan 0 (#{reads} : List (List Nat)) == #{tags.call(seen)}"
end
[false, true].each do |flag|
  array = [:first, :last]
  array.push(k: 1) if flag
  raise unless array.grep(Symbol) == [:first, :last]
  raise unless !flag || array.last.is_a?(Hash)
  events = flag ? "[(1, .push 4)]" : "[]"
  lines << "#guard Sigfactory.ArrayWrites.check (allowed decode [1,2]) 1 [1,2] #{events}"
end
SelectorReplay.verify(lines + checks)
puts "#{checks.size} inventory checks"
p results
