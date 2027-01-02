# frozen_string_literal: true

# Holds a type that the gem ships to what a conformance saw. A contract
# whose `write` adds no signature is certified on its observations alone, so
# nothing else asks whether its `gives` type holds them: a wrong type there
# passed every test.
#
# A gem in the shop's bundle needs none of this, since a case of
# test/probes/ holds the type to the value there. This is for the others.
#
# An observation is named as the conformances name it: "nil", "true",
# "false", or the name of the value's class. An Array is given by the names
# of its elements, and `:array` stands for one whose elements the
# conformance does not say.
#
# Boundary: it knows no superclass, so a type that names one of the seen
# class holds nothing here, and it refuses a form of type that it does not
# read. It loads no gem but rbs.

require "rbs"

module Contracts
  module ShippedValue
    module_function

    # The return types of the overloads that the contract gives the method.
    # The names of what was seen that one of them does not hold.
    def missed(contract, method, seen)
      row = contract.gives.find { _1.fetch(:method) == method } or raise ArgumentError, "#{contract.name} gives no #{method}"
      raise ArgumentError, "#{method}: name what the conformance saw" if seen.empty?
      type = without_block(row.fetch(:type))
      raise ArgumentError, "#{method} has type parameters, which no name of a class fills" if type.type_params.any?
      seen.reject { holds?(type.type.return_type, _1) }
    end

    # The one overload of a type, or the one that a call with no block
    # takes where every other overload needs a block, as File.open has.
    # Overloads that the arguments choose between stay refused.
    def without_block(text)
      return RBS::Parser.parse_method_type(text, require_eof: true) unless text.include?("|")

      overloads = RBS::Parser.parse_signature("class A\n  def a: #{text}\nend\n").last.first.members.first.overloads.map(&:method_type)
      return overloads.first if overloads.one?

      plain, blocked = overloads.partition { _1.block.nil? }
      raise ArgumentError, "#{text}: only one overload with no block beside overloads that need one is read" unless plain.one? && blocked.all? { _1.block&.required }

      plain.first
    end

    def holds?(type, seen)
      case type
      when RBS::Types::Bases::Nil then seen == "nil"
      when RBS::Types::Bases::Bool then %w[true false].include?(seen)
      when RBS::Types::Literal then type.to_s == seen
      when RBS::Types::Optional then seen == "nil" || holds?(type.type, seen)
      when RBS::Types::Union then type.types.any? { holds?(_1, seen) }
      when RBS::Types::ClassInstance
        name = type.name.to_s.delete_prefix("::")
        return name == seen && untyped?(type.args) if seen.is_a?(String)
        name == "Array" && (seen == :array ? untyped?(type.args) : seen.all? { holds?(type.args.fetch(0), _1) })
      # A type that says nothing holds no observation to anything.
      else raise ArgumentError, "#{type} is no type that an observation can be held to"
      end
    end

    # What a value holds inside, no name of its class says.
    def untyped?(arguments) = arguments.all?(RBS::Types::Bases::Any)
  end
end
