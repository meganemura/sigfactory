# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Pure: the trees of the app's texts in, the names that a string of Ruby
  # there may give a method once it runs as a file, out. Code from outside the app is
  # taken to change no type (ClosedWorld::OUTSIDE), and a file that the app
  # writes and then loads is no code from outside:
  #
  #   File.write(path, "class Order; def title = 1; end")
  #   load(path)
  #
  # It asks for the string alone and not for the way it takes to the file,
  # since a text has more ways to write a file than a reader can list. A
  # string put together from parts that say nothing by themselves is not seen.
  # A class that such a string opens may be any, so its names count on every
  # class: the methods it defines, calls, or spells, since a macro of the app
  # may define one by the name it is handed. Where it does more than that, as
  # with a variable that it writes, any name may be one of them.
  # It knows Prism and nothing of files.
  module WrittenCode
    # A word that each string it looks for holds.
    WORDS = /\b(?:class|module|def|define_\w+|undef_method|remove_method|alias_method|attr\w*|\w*eval|\w*exec|send|__send__|public_send|include|prepend|extend|refine|instance_variable_set|const_set)\b/ #: Regexp

    # The calls that change a class, or an object, that stands in front of
    # them. The main object has few of them itself, and `include` gives a
    # module to every object there.
    CHANGES = %i[
      define_method define_singleton_method undef_method remove_method alias_method attr attr_reader attr_writer attr_accessor
      class_eval module_eval instance_eval class_exec module_exec instance_exec send __send__ public_send include prepend extend refine
      instance_variable_set const_set
    ].freeze #: Array[Symbol]
    # The ones that need nothing in front of them.
    AT_THE_TOP = %i[include define_method eval using].freeze #: Array[Symbol]

    # What stands for a part of a string that the text does not give.
    PART = "zz_part" #: String
    # What a string of code may write besides a method.
    WRITES = [
      Prism::InstanceVariableWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode,
      Prism::ClassVariableWriteNode, Prism::ClassVariableAndWriteNode, Prism::ClassVariableOrWriteNode, Prism::ClassVariableOperatorWriteNode, Prism::ClassVariableTargetNode,
      Prism::GlobalVariableWriteNode, Prism::GlobalVariableAndWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableOperatorWriteNode, Prism::GlobalVariableTargetNode,
      Prism::ConstantWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode,
      Prism::ConstantPathWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathTargetNode,
      Prism::AliasGlobalVariableNode, Prism::SingletonClassNode, Prism::UndefNode, Prism::InterpolatedSymbolNode
    ].freeze #: Array[Class]

    # The names, none where no string changes a class, and nil where one may
    # change more than methods of names that the text shows.
    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[String]?
    def self.names(trees)
      found = [] #: Array[String]
      trees.each do |tree|
        Trees.nodes(tree).each do |node|
          strings(node).each do |text|
            nodes = code(text) or next
            found.concat(given(nodes) || (return nil))
          end
        end
      end
      found.uniq
    end

    # The string that a literal writes, with a name in place of each part that
    # the text does not give: one of a class (`class #{name}`), and one of a
    # local.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.strings(node)
      case node
      when Prism::StringNode then [node.unescaped]
      when Prism::InterpolatedStringNode then [PART.capitalize, PART].map { |name| node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : name }.join }
      else []
      end
    end
    private_class_method :strings

    # The nodes of a text that parses and holds a statement that may change a
    # class.
    #: (String) -> Array[Prism::Node]?
    def self.code(text)
      text = text.scrub
      return unless text.match?(WORDS)

      parsed = Trees.parse(text)
      return unless parsed.success?

      nodes = Trees.nodes(parsed.value)
      nodes if nodes.any? do |node|
        case node
        when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::DefNode then true
        when Prism::CallNode then AT_THE_TOP.include?(node.name) || (!node.receiver.nil? && CHANGES.include?(node.name))
        else false
        end
      end
    end
    private_class_method :code

    # The names in a string of code, nil where it may change more.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Array[String]?
    def self.given(nodes)
      found = nodes.flat_map do |node|
        return nil if WRITES.any? { node.is_a?(_1) }

        case node
        when Prism::DefNode, Prism::CallTargetNode
          # What a class keeps of an object stands on every value that its
          # objects are made from, and not on the name of a method.
          return nil if node.name == :initialize

          [node.name.to_s]
        when Prism::CallNode
          return nil if node.name == :new || CHANGES.include?(node.name) || AT_THE_TOP.include?(node.name)

          # A call may be the one that hands a private method another value.
          [node.name.to_s]
        when Prism::CallOperatorWriteNode, Prism::CallAndWriteNode, Prism::CallOrWriteNode then [node.read_name.to_s, node.write_name.to_s]
        when Prism::SymbolNode, Prism::StringNode
          return nil if code(node.unescaped)

          [node.unescaped.scrub]
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::InterpolatedStringNode then node.slice.downcase.include?(PART) ? [PART] : []
        else []
        end
      end
      found unless found.any? { _1.downcase.include?(PART) }
    end
    private_class_method :given
  end
end
