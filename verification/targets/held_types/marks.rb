# frozen_string_literal: true

require "prism"

# Finds the expressions of a template in the Ruby that its handler makes, and
# puts a call around some of them. A place is where one starts and ends, in
# bytes, and the number of its value. It knows nothing of the plan, since the
# run that is watched loads it too.
module HeldTypes
  module Marks
    VALUES = [
      Prism::CallNode, Prism::YieldNode, Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode,
      Prism::InstanceVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode
    ].freeze

    class << self
      # `$HELD_VALUES[id, self, (...)]` around each place. A global reads the
      # same on any self and after a name that takes an argument.
      def put(code, places)
        cuts = places.flat_map { |from, to, id| [[from, 1, from - to, "$HELD_VALUES[#{id},self,("], [to, 0, to - from, ")]"]] }
        out = code.b
        cuts.sort_by { _1[0, 3] }.reverse_each { |at, _, _, text| out.insert(at, text) }
        out.force_encoding(code.encoding)
      end

      # The places of one code in another that a handler made of the same
      # template, as it does for a mail in text and in HTML, or nil where the
      # two do not hold the same expressions in the same order.
      def moved(planned, places, code, source)
        return places if planned == code

        old, new = [planned, code].map { |text| parsed(text).map { |node| [node.location.start_offset - FRONT, node.location.end_offset - FRONT, head(node)] }.select { said?(source, _1[2]) } }
        return unless old.map { squeezed(_1[2]) } == new.map { squeezed(_1[2]) }

        now = old.zip(new).to_h { |was, is| [was[0, 2], is[0, 2]] }
        places.map { |from, to, id| [*(now[[from, to]] || (return nil)), id] }
      end

      # The nodes that give a value where a call can stand around them.
      def nodes(node, found = [])
        case node
        # A name that stands for itself as a value, what is asked and not run,
        # and a pattern.
        when Prism::ImplicitNode, Prism::DefinedNode then return found
        when Prism::InNode
          nodes(node.statements, found) if node.statements
          return found
        when Prism::MatchPredicateNode, Prism::MatchRequiredNode then return nodes(node.value, found)
        end
        found << node if VALUES.include?(node.class) && !(node.is_a?(Prism::CallNode) && node.attribute_write?)
        # The path of a constant is no value of its own.
        node.compact_child_nodes.each { nodes(_1, found) } unless node.is_a?(Prism::ConstantPathNode)
        found
      end

      # Where a call ends ahead of its block, as scarp gives it.
      def ending(node)
        at = node.location
        return at unless node.is_a?(Prism::CallNode)
        return node.block.location if node.closing_loc.nil? && node.block.is_a?(Prism::BlockArgumentNode)

        # `!x`, `not x`, and `-x` have their name in front of what they are called on.
        return at if node.receiver && node.message_loc && node.message_loc.start_offset < node.receiver.location.start_offset

        node.closing_loc || node.arguments&.location || node.message_loc || at
      end

      # A handler copies what the template says. What the file does not hold, as
      # the calls that fill the buffer, is the handler's own.
      def said?(source, text) = squeezed(source).include?(squeezed(text))

      private

      # A template may yield, which only a def can.
      OPEN = "def x\n"
      FRONT = OPEN.bytesize
      private_constant :OPEN, :FRONT

      def parsed(code) = nodes(Prism.parse("#{OPEN}#{code}\nend").value)
      def head(node) = node.slice.byteslice(0, ending(node).end_offset - node.location.start_offset)

      # A handler may take the space of a template away.
      def squeezed(text) = text.gsub(/\s+/, "")
    end
  end
end
