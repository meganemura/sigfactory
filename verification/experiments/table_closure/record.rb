# frozen_string_literal: true

# Private, hand-authored promises. Run on a fresh signature copy. One record
# connects a nil-filtering producer with the keywords of one constructor.
require "json"
require "rbs"
require "fileutils"

src, spec, dest, mode = ARGV
raise "Unknown mode" unless %w[producer constructor both].include?(mode)
raise "Destination exists" if File.exist?(dest)

plan = JSON.parse(File.read(spec))
owner, source, fields = plan.fetch_values("owner", "producer", "fields")
file = plan.fetch("file")
raise "Expected relative signature" unless file.match?(%r{\A[\w/]+\.rbs\z}) && !file.start_with?("/")

text = File.read(File.join(src, file))
decls = RBS::Parser.parse_signature(text).last.select { _1.name.to_s == owner }
raise "Ambiguous owner" unless decls.one?

methods = decls.first.members.grep(RBS::AST::Members::MethodDefinition)
find = lambda do |name, kind|
  matches = methods.select { _1.kind == kind && _1.name.to_s == name }
  raise "Ambiguous method" unless matches.one? && matches.first.overloads.one?

  matches.first.overloads.first.method_type.type
end
init = find.call("initialize", :instance)
result = find.call(source, :singleton).return_type
params = init.required_keywords.merge(init.optional_keywords).transform_keys(&:to_s)
raise "Keyword mismatch" unless params.keys.sort == fields.keys.sort && !init.rest_keywords

edits = []
fields.each do |key, spelling|
  raise "Invalid key" unless /\A[a-z_]\w*\z/.match?(key)
  raise "Missing type" if spelling.match?(/\b(untyped|top|void|Object)\b/)
  RBS::Parser.parse_type(spelling, require_eof: true)
  param = params.fetch(key)
  raise "Already typed" unless param.type.location.source == "untyped"

  edits << [param.type.location, spelling] unless mode == "producer"
end
raise "Unexpected producer" unless result.to_s == "::Hash[untyped, untyped] | nil"
record = fields.map { |key, type| "#{key}: #{type}" }.join(", ")
edits << [result.location, "{ #{record} } | nil"] unless mode == "constructor"
edits.sort_by { |loc, _| -loc.start_pos }.each { |loc, type| text[loc.start_pos...loc.end_pos] = type }
RBS::Parser.parse_signature(text)
FileUtils.cp_r(src, dest)
File.write(File.join(dest, file), text)
puts "#{mode} changed #{edits.size} slots by promise"
