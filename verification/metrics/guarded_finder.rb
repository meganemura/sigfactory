# frozen_string_literal: true

require "rbs"

# Compare a local declaration snapshot only. No inherited lookup or runtime evidence.
def matches?(source, model)
  declarations = RBS::Parser.parse_signature(source).last
  expected = [
    "(::Integer | ::String id) -> #{model}",
    "(::Array[::Integer] ids) -> ::Array[#{model}]",
    "(::Integer, ::Integer, *::Integer) -> ::Array[#{model}]",
    "() { (#{model}) -> boolish } -> #{model}?"
  ]
  %w[ActiveRecord_Relation ActiveRecord_AssociationRelation].all? do |suffix|
    classes = declarations.grep(RBS::AST::Declarations::Class).select do |decl|
      decl.name.to_s == "#{model}::#{suffix}"
    end
    next false unless classes.one?
    methods = classes.first.members.grep(RBS::AST::Members::MethodDefinition)
    %i[find find_by].all? do |name|
      defs = methods.select { |m| m.name == name }
      next false unless defs.one? && defs.first.kind == :instance && !defs.first.overloading?
      types = defs.first.overloads.map(&:method_type)
      if name == :find
        types.map(&:to_s) == expected
      else
        !types.empty? && types.all? { |t| t.type.return_type.to_s == "#{model}?" }
      end
    end
  end
end

source = File.read(ARGV.fetch(0))
model = ARGV.fetch(1)
abort "unsupported declaration" unless matches?(source, model)
puts "both relation declarations match"
