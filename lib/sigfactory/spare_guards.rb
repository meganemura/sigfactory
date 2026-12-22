# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "call_shapes"
require_relative "results"

module Sigfactory
  # Pure: a Ruby text in, the defs whose one exit is a call with `&.`, out,
  # as `def renamed = email&.gsub("@", "-")`. The checkers add nil to the
  # value of such a call whatever its receiver is. Where the receiver's type
  # has no nil, the code guards against a nil that the types say never comes,
  # and `String | nil` is wider than the one or the other: where the types are
  # right it is String, and a call that hands it on is refused for a nil that
  # it never gets. So the def's result stays untyped there. The nil is not
  # taken off instead, since the author may know of one that the types miss,
  # such as an unsaved record's. It knows Prism and nothing of Steep or files.
  module SpareGuards
    # @rbs line: Integer -- the line of the def
    # @rbs call: Integer -- the line where the call starts
    # @rbs name: String -- the name of the method it calls
    Found = Data.define(:line, :call, :name)

    # The classes and modules that nil is an object of, too.
    ABOVE_NIL = %w[::Object ::Kernel ::BasicObject ::NilClass].freeze #: Array[String]

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      return [] unless text.include?("&.")

      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      found = nodes.filter_map do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode) && (last = CallShapes.exit_of(node)).is_a?(Prism::CallNode) && last.safe_navigation?

        Found.new(line: node.location.start_line, call: last.location.start_line, name: last.name.to_s)
      end
      # A result identifies its def by line.
      lines = nodes.grep(Prism::DefNode).map { _1.location.start_line }.tally
      found.select { lines[_1.line] == 1 }
    end

    # Whether a value of the type, as the checker had it before the guard, is
    # an object of a class, which nil is not.
    # @rbs type: String?
    #: (String?) -> bool
    def self.never_nil?(type)
      !type.nil? && Results.arms(type).all? { |arm| arm.match?(/\A(?:::[A-Z]\w*)+(?:\[.*\])?\z/m) && !ABOVE_NIL.include?(arm) }
    end
  end
end
