# frozen_string_literal: true

# Make a new signature tree. Neither the app nor its generated files change.
require_relative "compare"

root, delta, dest = ARGV
wanted = candidates(delta)
raise "Empty delta" if wanted.empty?
Dir.mkdir(dest, 0700)
seen = Set.new
Dir.glob("**/*.rbs", base: root).each do |path|
  text = File.read(File.join(root, path))
  edits = []
  if text.scan(/^class ::([\w:]+)/).flatten.intersect?(wanted.keys.map(&:first))
    RBS::Parser.parse_signature(text).last.grep(RBS::AST::Declarations::Class).each do |decl|
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        key = [decl.name.to_s.delete_prefix("::"), m.name.to_s]
        next unless m.kind == :instance && wanted.key?(key)
        raise "Ambiguous declaration" unless seen.add?(key) && m.overloads.one?

        loc = m.overloads.first.method_type.type.return_type.location
        raise "Expected untyped" unless text[loc.start_pos...loc.end_pos] == "untyped"

        edits << [loc.start_pos, loc.end_pos, wanted.fetch(key)]
      end
    end
  end
  edits.sort.reverse_each { |a, b, type| text[a...b] = type }
  RBS::Parser.parse_signature(text) unless edits.empty?
  output = File.join(dest, path)
  FileUtils.mkdir_p(File.dirname(output))
  File.write(output, text)
end
raise "Missing declarations" unless seen == wanted.keys.to_set
puts "Replaced #{seen.size} returns"
