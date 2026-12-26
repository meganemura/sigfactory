# frozen_string_literal: true

# Run with the independent rubydex bundle, never the application's bundle.
# Static separation is a lead only: later dispatch and dynamic definitions
# can invalidate it. Print counts, never a list of application locations.
require "json"
require "rubydex"
require "set"
abort "use rubydex 0.4.4" unless Rubydex::VERSION == "0.4.4"

def index(paths)
  graph = Rubydex::Graph.new
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  graph.index_all(paths)
  graph.resolve
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  puts JSON.generate(files: paths.size, seconds: elapsed.round(3))
  graph
end

def receiver(name)
  name.sub(/::<[^>]+>\z/, "")
end

def known_methods(graph, owners)
  graph.declarations.filter_map do |d|
    next unless d.is_a?(Rubydex::Method) && d.owner
    owner = receiver(d.owner.name)
    next unless owners.include?(owner)

    [owner, d.owner.is_a?(Rubydex::SingletonClass), d.name.split("#").last.delete_suffix("()")]
  end.to_set
end

def gem_file(gem, path)
  return unless path.match?(%r{\A[\w./-]+\.rb\z}) && !path.split("/").include?("..")
  files = ["vendor/bundle/ruby/*/gems/#{gem}-[0-9]*/#{path}",
           "vendor/bundle/ruby/*/bundler/gems/*/#{gem}/#{path}",
           "vendor/bundle/ruby/*/bundler/gems/#{gem}-*/#{path}"].flat_map { Dir[_1] }.uniq
  File.expand_path(files.first) if files.one?
end

paths = Dir["{app,lib}/**/*.rb"].sort.map { File.expand_path(_1) }
graph = index(paths)
facts = JSON.parse(File.read(".sigfactory/facts.json")).fetch("namespaces")
owners = facts.map { _1.fetch("name") }.to_set
common = owners.select { graph[_1].is_a?(Rubydex::Namespace) }.to_set
live = facts.flat_map do |ns|
  next [] unless common.include?(ns["name"])
  ns.fetch("defined_methods").map { [ns["name"], _1["singleton"], _1["name"]] }
end.to_set
static = known_methods(graph, common)
refs = graph.method_references.to_a
puts JSON.generate(namespaces: owners.size, shared: common.size, both: (live & static).size,
                   static_only: (static - live).size, live_only: (live - static).size,
                   references: refs.size, with_receiver: refs.count { _1.receiver })

sites = JSON.parse(File.read(ARGV.fetch(0))).filter_map do |kind, key, _, type, reason|
  next if type || kind != "parameters" || !reason
  match = reason.match(/\A([\w-]+) (\S+\.rb):(\d+) may call (\S+?),/)
  if (call = reason.match(/\Athe call at (\S+\.rb):(\d+) passes .* and may reach it, on a receiver/))
    next [key, File.expand_path(call[1]), call[2].to_i, key.split(/[.#]/).last]
  end
  next unless match
  gem, path, line, name = match.captures
  [key, gem_file(gem, path), line.to_i, name]
end
full = index(paths + (sites.filter_map { _1[1] }.uniq - paths))
locations = full.method_references.group_by do |ref|
  [File.expand_path(ref.location.to_file_path), ref.location.start_line + 1, ref.name]
end
rows = sites.map do |key, path, line, name|
  next :missing_file unless path
  matches = locations.fetch([path, line, name], [])
  next :no_direct_reference if matches.empty?
  next :unknown if matches.any? { !_1.receiver.is_a?(Rubydex::Namespace) }
  target = key.split(/[.#]/).first
  next :unindexed_target unless full[target].is_a?(Rubydex::Namespace)
  next :overlap if matches.any? do |ref|
    ref.receiver.ancestors.any? { receiver(_1.name) == target } ||
      full[target].ancestors.any? { _1.name == receiver(ref.receiver.name) }
  end
  :separate_in_index
end
puts JSON.generate(guarded_parameters: sites.size, methods: sites.map(&:first).uniq.size, reasons: rows.tally)
separate = sites.zip(rows).filter_map { |site, status| site if status == :separate_in_index }
puts JSON.generate(candidate_methods: separate.map(&:first).uniq.size, candidate_sites: separate.uniq.size)
