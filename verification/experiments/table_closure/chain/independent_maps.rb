# frozen_string_literal: true

require_relative "yield_relays"

module Chain
  # Array#map returns a fresh array. An alias may change the input
  # during iteration, so never project even a previously known element.
  class IndependentMaps < YieldRelays
    UNKNOWN_INPUT = Object.new.freeze

    def required_evidence = :independent_map

    def value(node,ctx)
      terms = super
      throw :stop,:element_dependency if terms.include?(UNKNOWN_INPUT)
      terms
    end

    SCALARS = {any?: "bool", all?: "bool", none?: "bool", one?: "bool", count: "::Integer"}.freeze

    def array_receiver(node,ctx)
      return true if Prism::ArrayNode===node
      terms = receiver_terms(node,ctx)
      terms.each do |term|
        next if term=="::Array"
        throw :stop,:receiver_shape unless String===term
        array_members(RBS::Parser.parse_type(term,require_eof:true))
      end
      throw :stop,:receiver_shape if terms.empty?
      false
    rescue RBS::ParsingError
      throw :stop,:receiver_shape
    end

    def send_result(node,ctx)
      return super unless node.receiver && (SCALARS.key?(node.name) || %i[map collect filter_map].include?(node.name)) &&
        Prism::BlockNode===node.block
      events[@current] << :map_attempt
      throw :stop,:shape if node.arguments || node.safe_navigation?
      check_block(node.block)
      parts = direct_parts(node.block)
      throw :stop,:nonlocal if parts.any? { |n| Prism::ReturnNode===n }
      jumps = parts.grep(Prism::BreakNode).flat_map { |n| scalar_jump(n) }
      fresh = array_receiver(node.receiver,ctx)
      verify_builder("Array",node.name,fresh)
      events[@current] << :array_dispatch
      if SCALARS.key?(node.name)
        @needs << :independent_map
        return [SCALARS.fetch(node.name)] + jumps
      end
      output = block_value(Frame.new(node,ctx,@frame),[UNKNOWN_INPUT])
      output = output - ["nil","false"] if node.name==:filter_map
      @needs << :independent_map
      build("Array",output) + jumps
    end
  end
end
