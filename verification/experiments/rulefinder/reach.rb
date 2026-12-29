# frozen_string_literal: true

require "prism"

ORIGINAL = [%i[map length], %i[select join], %i[select length], %i[rotate join], %i[rotate length]] +
           [:where].product(%i[first last []])
PRED = %i[filter_map map select reject compact uniq].product(%i[empty? any? none? all? one?])
PAIRS = ORIGINAL + [:where].product(%i[fetch values_at]) + [:flat_map].product(%i[values_at first last]) +
        [:filter_map].product(%i[first last fetch values_at]) + PRED
raise unless PAIRS.uniq.size == 47

def git(*args)
  IO.popen(["git", *args], "rb") { _1.read }.tap { raise unless $?.success? }
end

def files(root)
  %w[campfire codetriage lobsters writebook].each do |name|
    path = File.join(root, name)
    sha = git("-C", __dir__, "rev-parse", "HEAD:verification/targets/#{name}").strip
    repo = ["-C", path]
    blobs = git(*repo, "ls-tree", "-rz", sha).split("\0").filter_map do |entry|
      meta, file = entry.split("\t", 2)
      next unless meta.start_with?("100") && file.end_with?(".rb")
      [meta.split.last, file]
    end
    raise unless blobs.any? { |_, f| f.start_with?("app/") }
    IO.popen(["git", *repo, "cat-file", "--batch"], "r+b") do |io|
      blobs.each do |oid, file|
        io.puts oid
        io.flush
        id, kind, size = io.gets.split
        raise unless id == oid && kind == "blob"
        src = io.read(size.to_i)
        raise unless io.read(1) == "\n"
        yield file, src, name
      end
    end
    raise unless $?.success?
  end
end

def walk(node, &block)
  yield node
  node.compact_child_nodes.each { walk(_1, &block) }
end

def chains(src)
  result = Prism.parse(src)
  raise "Parse failure" unless result.success?
  walk(result.value) do |sink|
    next unless sink.is_a?(Prism::CallNode) && sink.receiver.is_a?(Prism::CallNode)
    producer = sink.receiver
    yield [producer.name, sink.name], producer, sink
  end
end

def args(call)
  call.arguments&.arguments || []
end

# A shape gate for these snapshots. Unhandled overloads stay unknown.
def status(p, s, parents)
  return :unknown if p.safe_navigation? || s.safe_navigation? || s.block
  return :outside if %i[join length].include?(s.name) && !args(s).empty?
  return :outside if p.name == :filter_map && s.name == :first && !args(s).empty?
  return :unknown unless p.name == :where && %i[first last].include?(s.name)
  return :outside if args(p).empty?
  return :unknown unless !p.block && args(s).empty? && p.receiver.is_a?(Prism::ConstantReadNode)
  return :unknown unless %i[keyword_hash_node hash_node string_node].include?(args(p).first.type)
  name = p.receiver.slice
  seen = []
  until name == "ActiveRecord::Base"
    return :unknown if seen.include?(name) || !parents.key?(name) || parents[name].uniq.size != 1
    seen << name
    name = parents[name].first
  end
  :conditional_model
end

def measure(root)
  parents = Hash.new { |h, app| h[app] = Hash.new { |g, k| g[k] = [] } }
  hits = []
  freq = Hash.new(0)
  sizes = Hash.new(0)
  files(root) do |file, src, app|
    primary = file.start_with?("app/", "lib/")
    sizes[primary ? :production : :elsewhere] += 1
    if primary
      walk(Prism.parse(src).value) do |n|
        next unless n.is_a?(Prism::ClassNode) && n.superclass
        parents[app][n.constant_path.slice] << n.superclass.slice
      end
    end
    chains(src) do |pair, p, s|
      freq[pair] += 1 if primary
      hits << [primary, pair, p, s, app] if PAIRS.include?(pair)
    end
  end
  puts sizes.inspect
  [ORIGINAL, PAIRS].each do |set|
    rows = hits.select { |_, pair, *| set.include?(pair) }
    main = rows.select(&:first)
    counts = main.map { |_, _, p, s, app| status(p, s, parents[app]) }.tally
    puts "#{set.size} pairs, #{rows.size} all Ruby, #{main.size} production, #{counts}"
    puts main.group_by { _1[1] }.transform_values(&:size).inspect
  end
  puts freq.sort_by { |pair, count| [-count, pair] }.take(12).inspect
end

measure(ARGV.fetch(0)) if $PROGRAM_NAME == __FILE__
