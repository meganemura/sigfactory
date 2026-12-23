# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "redefined"

module Sigfactory
  # Where a call of raise or fail is surely Ruby's own Kernel's, which never
  # returns, so an exit that ends with it gives no value. Two questions, each
  # answered from what the text shows and nothing else:
  #
  # - whose call it is (calls): one on self in a def that stands in the body
  #   of a class or a module. The caller asks every object that runs the def
  #   (Signatures::Writer#raising_owners), since Thread and Fiber have a
  #   raise that returns.
  # - whether the app gives the name to anything (free): no text defines it,
  #   and none spells it for a call to write a method from, as
  #   `config_accessor :raise` does.
  #
  # Pure: texts in, places and names out. It knows Prism and nothing of
  # Steep, Rails, or files.
  module Raises
    NAMES = %w[raise fail].freeze #: Array[String]

    # What every object inherits from, so its methods run on any object.
    ROOTS = %w[Object Kernel BasicObject].freeze #: Array[String]

    # One such call: the place of its name, as the checker counts columns,
    # and the class or module around the def. own is true in a def of the
    # class or module itself, whose self is that class or module.
    Call = Data.define(
      :line, #: Integer
      :column, #: Integer
      :name, #: String
      :owner, #: String
      :own #: bool
    )

    # The names that no text of the app gives to a method.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[String]
    def self.free(texts)
      definitions = Redefined.definitions(texts)
      NAMES.reject { |name| definitions.any? { ClosedWorld.gives?(_1, name) } || texts.each_value.any? { spelled?(_1, name) } }
    end

    # Whether a text spells the name as a symbol, a string, or a key,
    # whatever takes it: a list of the calls that write a method from a name
    # is never whole. A setting of another object, as
    # `config.active_support.disallowed_deprecation = :raise`, names none.
    # @rbs text: String
    # @rbs name: String
    #: (String, String) -> bool
    def self.spelled?(text, name)
      return false unless text.include?(name)

      nodes = [Prism.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        case node
        when Prism::SymbolNode, Prism::StringNode then return true if node.unescaped.scrub == name
        when Prism::CallNode
          given = node.arguments&.arguments || [] #: Array[Prism::Node]
          if node.attribute_write? && node.name != :[]= && node.receiver && !node.receiver.is_a?(Prism::SelfNode) && given.first.is_a?(Prism::SymbolNode)
            nodes << node.receiver if node.receiver
            next
          end
        end
        nodes.concat(node.compact_child_nodes)
      end
      false
    end

    # The calls of raise and fail on self in the defs of the text's classes
    # and modules. A def in a block, in a def, in `class << other`, or on
    # another object is on no class the text shows, and is left out. So is a
    # class written as a path inside another one, whose name the text does
    # not settle.
    # @rbs text: String
    #: (String) -> Array[Call]
    def self.calls(text)
      return [] unless NAMES.any? { text.include?(_1) }

      found = [] #: Array[Call]
      gather(Prism.parse(text).value, nil, false, found)
      found
    end

    # @rbs node: Prism::Node
    # @rbs around: String? -- the class or module whose body this is, nil where none is settled
    # @rbs own: bool -- whether the body is of `class << self`
    # @rbs found: Array[Call]
    #: (Prism::Node, String?, bool, Array[Call]) -> void
    def self.gather(node, around, own, found)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        path = node.constant_path.slice
        name = path.delete_prefix("::") if around == "" || path.start_with?("::")
        name = "#{around}::#{path}" if name.nil? && around && !own && !path.include?("::")
        node.body&.then { gather(_1, name, false, found) }
      when Prism::SingletonClassNode
        node.body&.then { gather(_1, around, true, found) } if node.expression.is_a?(Prism::SelfNode) && !own && around != ""
      when Prism::DefNode
        return if around.nil? || around == "" || (node.receiver && (own || !node.receiver.is_a?(Prism::SelfNode)))

        kernel(node, around, own || !node.receiver.nil?, found)
      when Prism::BlockNode, Prism::LambdaNode then nil
      when Prism::ProgramNode then gather(node.statements, "", false, found)
      else node.compact_child_nodes.each { gather(_1, around, own, found) }
      end
    end
    private_class_method :gather

    # The calls in one def, blocks included: a block that another object
    # runs has that object as its self only where the checker says so.
    #: (Prism::DefNode, String, bool, Array[Call]) -> void
    def self.kernel(definition, owner, own, found)
      nodes = [definition.parameters, definition.body].compact #: Array[Prism::Node]
      nodes.each do |node|
        next if node.is_a?(Prism::DefNode) || node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::SingletonClassNode)

        if node.is_a?(Prism::CallNode) && NAMES.include?(node.name.to_s) && (at = node.message_loc) && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
          found << Call.new(line: at.start_line, column: at.start_character_column, name: node.name.to_s, owner:, own:)
        end
        nodes.concat(node.compact_child_nodes)
      end
    end
    private_class_method :kernel
  end
end
