# frozen_string_literal: true

require_relative "nullable_chain"
require "json"
require "rbs"

# Candidate contracts only. A direct declaration does not establish
# effective lookup. Use the original report, without any NilClass overlay.
root, report, *names = ARGV
abort "usage: ROOT REPORT NAME..." if names.empty?
decls = Hash.new { |h, k| h[k] = [] }
Dir.glob("sig/sigfactory/**/*.rbs", base: root).each do |path|
  RBS::Parser.parse_signature(File.read(File.join(root, path))).last.each do |decl|
    next unless decl.is_a?(RBS::AST::Declarations::Class)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.kind == :instance
      decls[[decl.name.to_s, m.name.to_s]] << m
    end
  end
end
contracts = {}
decls.each do |key, members|
  next unless members.one?
  member = members.first
  next if member.overloading? || !member.overloads.one?
  mt = member.overloads.first.method_type
  next unless mt.type_params.empty? && !mt.block&.required
  fn = mt.type
  next unless fn.is_a?(RBS::Types::Function) && fn.required_positionals.empty? &&
    fn.trailing_positionals.empty? && fn.required_keywords.empty?
  type = fn.return_type
  inner = if type.is_a?(RBS::Types::Optional)
            type.type
          elsif type.is_a?(RBS::Types::Union) && type.types.size == 2 && type.types.one? { _1.is_a?(RBS::Types::Bases::Nil) }
            type.types.find { !_1.is_a?(RBS::Types::Bases::Nil) }
          else
            type
          end
  next unless inner.is_a?(RBS::Types::ClassInstance) && inner.args.empty? && inner.name.absolute?
  contracts[key] = type.to_s
end
files = JSON.parse(File.read(report), freeze: true).fetch("files")
rows = files.flat_map do |file|
  next [] unless file["kind"] == "ruby"
  NullableChain.project(File.read(File.join(root, file["path"])), file, raises_on_nil: names, contracts:)
end
puts JSON.generate(rows)
