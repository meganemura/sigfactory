# frozen_string_literal: true

require "fileutils"
require "json"
require "prism"
require "rbs"

# Source-only edits to compiled templates. Never execute a checker probe.
def fields(path)
  rows = RBS::Parser.parse_signature(File.read(path)).last.flat_map do |decl|
    decl.members.grep(RBS::AST::Members::InstanceVariable).map do |field|
      [[decl.name.to_s, field.name], field.type.to_s]
    end
  end
  raise "Repeated field" unless rows.to_h.size == rows.size

  rows.to_h
end

def reads(node, chosen, owner = nil, result = [])
  if node.is_a?(Prism::ClassNode)
    owner = node.constant_path.slice
  elsif node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)
    owner = nil
  elsif node.is_a?(Prism::InstanceVariableReadNode) && chosen.key?([owner, node.name])
    result << [owner, node.name, node.location]
  end
  node.compact_child_nodes.each { reads(_1, chosen, owner, result) }
  result
end

base, trial, templates, dest = ARGV
prior = fields(base)
added = fields(trial).reject { |key, _| prior.key?(key) }
Dir.mkdir(dest, 0700)
hits = []
skips = 0
JSON.parse(File.read(File.join(templates, "templates.json"))).fetch("templates").each do |entry|
  path = entry["compiled"]
  next unless path
  raise "Unsafe path" if path.start_with?("/") || path.split("/").include?("..")

  text = File.read(File.join(templates, path))
  parsed = Prism.parse(text)
  unless parsed.success?
    skips += 1
    next
  end
  matches = reads(parsed.value, added)
  { "original" => "", "valid" => ".to_s", "invalid" => ".missing_shop_operation" }.each do |kind, suffix|
    next if matches.empty? && kind != "original"

    candidate = text.b.dup
    matches.sort_by { _3.end_offset }.reverse_each do |owner, name, loc|
      candidate[loc.start_offset...loc.end_offset] = "(#{name}#{suffix})" unless suffix.empty?
      hits << [path, loc.start_line, owner, name] if kind == "invalid"
    end
    candidate.force_encoding(text.encoding)
    raise "Malformed probe" unless Prism.parse(candidate).success?

    output = File.join(dest, kind, path)
    FileUtils.mkdir_p(File.dirname(output))
    File.write(output, candidate)
  end
end
File.write(File.join(dest, "sites.json"), JSON.generate(hits))
puts "#{added.size} fields added, #{hits.map { _1.last(2) }.uniq.size} reached, #{hits.size} reads, #{skips} unparsed"
