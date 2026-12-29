# frozen_string_literal: true

# Take an independently defined subset of the additions. Keep original
# declarations byte-for-byte. No narrowing of an optional result.
require "fileutils"
require "rbs"

base, trial, output, containers = ARGV
raise "Unknown option" unless [nil, "--containers"].include?(containers)
raise "Use a fresh destination" if File.exist?(output)
relative = "sigfactory/_views.rbs"
def declarations(text)
  RBS::Parser.parse_signature(text).last.flat_map do |owner|
    owner.members.grep(RBS::AST::Members::InstanceVariable).map do |member|
      [[owner.name.to_s, member.name], member]
    end
  end.to_h
end

old = File.read(File.join(base, relative))
newer = File.read(File.join(trial, relative))
before = declarations(old)
added = declarations(newer).reject { |key, _| before.key?(key) }
omit = added.select do |_, m|
  m.type.is_a?(RBS::Types::Optional) || m.type.to_s.match?(/\bnil\b/) ||
    (!containers && m.type.to_s.match?(/\buntyped\b/))
end
def without(text, members)
  result = text.dup
  members.values.sort_by { -_1.location.start_pos }.each do |m|
    loc = m.location
    raise "Unexpected indentation" unless result[loc.start_pos - 2, 2] == "  " && result[loc.end_pos] == "\n"
    result[(loc.start_pos - 2)..loc.end_pos] = ""
  end
  result
end
raise "Unrelated edits" unless without(newer, added) == old
text = without(newer, omit)
raise "Unexpected size" unless declarations(text).size == before.size + added.size - omit.size

FileUtils.cp_r(base, output)
File.write(File.join(output, relative), text)
puts "#{added.size - omit.size} kept, #{omit.size} omitted"
