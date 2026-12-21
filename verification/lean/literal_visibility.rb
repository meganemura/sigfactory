# frozen_string_literal: true

require "rbs"

module LiteralVisibility
  # Only absolute, top-level, non-generic modules. Require all members
  # across reopenings to be ordinary methods or visibility markers.
  def self.path(text, written, owner, name)
    members = written.members(owner)
    prepends, rest = members.partition { _1.is_a?(RBS::AST::Members::Prepend) }
    return [".unknown"] unless simple?(rest)
    return [] if prepends.empty?
    declarations = RBS::Parser.parse_signature(text).last
    prepends.reverse.map do |edge|
      key = edge.name.to_s
      next ".unknown" unless key.match?(/\A::[A-Z]\w*\z/) && edge.args.empty?
      parts = declarations.select { _1.respond_to?(:name) && _1.name.to_s.delete_prefix("::") == key.delete_prefix("::") }
      next ".unknown" if parts.empty? || !parts.all? { |part|
        part.is_a?(RBS::AST::Declarations::Module) && part.type_params.empty? && part.self_types.empty?
      }
      body = written.members(key)
      next ".unknown" unless simple?(body) && parts.sum { _1.members.size } == body.size
      written.methods(key, name).empty? ? ".miss" : ".hit"
    end
  end

  def self.simple?(members)
    members.all? do |member|
      case member
      when RBS::AST::Members::MethodDefinition, RBS::AST::Members::Public, RBS::AST::Members::Private
        true
      else
        false
      end
    end
  end

  # Contracts::Written flattens reopened owners. Preserve the lexical
  # boundaries in a second parse of exactly the same bytes.
  def self.index(text)
    builder = RBS::DefinitionBuilder::MethodBuilder.new(env: RBS::Environment.new)
    result = {}
    visit = lambda do |decl|
      next unless decl.respond_to?(:members)
      builder.each_rbs_member_with_accessibility(decl.members) do |member, default|
        if member.is_a?(RBS::AST::Members::MethodDefinition)
          result[member.location.start_pos] = (member.visibility || default) == :public
        else
          visit.call(member)
        end
      end
    end
    RBS::Parser.parse_signature(text).last.each(&visit)
    result
  end
end
