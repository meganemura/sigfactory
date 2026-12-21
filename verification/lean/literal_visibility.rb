# frozen_string_literal: true

require "rbs"

module LiteralVisibility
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
