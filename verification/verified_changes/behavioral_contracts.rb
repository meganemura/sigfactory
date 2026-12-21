# frozen_string_literal: true

require "rbs"

module VerifiedChanges
  class BehavioralDiff
    # Entry assumptions only. No type restriction is applied to inlined calls.
    def self.contracts(text, owner)
      _, directives, declarations = RBS::Parser.parse_signature(text)
      klass = declarations.first
      unless directives.empty? && declarations.one? && klass.is_a?(RBS::AST::Declarations::Class) &&
             klass.name.to_s == owner.to_s && klass.type_params.empty? && !klass.super_class
        raise Unknown, "unsupported RBS class"
      end
      klass.members.each_with_object({}) do |m, index|
        unless m.is_a?(RBS::AST::Members::MethodDefinition) && m.kind == :instance && !index.key?(m.name)
          raise Unknown, "unsupported or duplicate RBS member"
        end
        index[m.name] = m
      end
    rescue RBS::ParsingError
      raise Unknown, "invalid RBS"
    end

    def self.entry_scope(pair, name, arity)
      return arity.zero? ? :zero : :nullable unless pair
      old, current = pair.map { _1.fetch(name) { raise Unknown, "missing RBS" } }
      raise Unknown, "signature changed" unless old.location.source == current.location.source
      raise Unknown, "unsupported overload" unless old.overloads.one? && !old.overloading?
      signature = old.overloads.first.method_type
      fn = signature.type
      unless signature.type_params.empty? && !signature.block && fn.is_a?(RBS::Types::Function) &&
             fn.optional_positionals.empty? && !fn.rest_positionals && fn.trailing_positionals.empty? &&
             !fn.has_keyword? && fn.required_positionals.size == arity
        raise Unknown, "unsupported or incompatible RBS inputs"
      end
      return :zero if arity.zero?
      input = fn.required_positionals.first.type
      return :boolean if input.is_a?(RBS::Types::Bases::Bool)
      return :nullable if input.is_a?(RBS::Types::Optional) && input.type.is_a?(RBS::Types::Bases::Bool)
      raise Unknown, "unsupported input type"
    end
  end
end
