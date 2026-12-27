# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # Pure: the trees of the app's texts in, whether a string there is Ruby that
  # changes a class once it runs as a file, out. Code from outside the app is
  # taken to change no type (ClosedWorld::OUTSIDE), and a file that the app
  # writes and then loads is no code from outside:
  #
  #   File.write(path, "class Order; def title = 1; end")
  #   load(path)
  #
  # It asks for the string alone and not for the way it takes to the file,
  # since a text has more ways to write a file than a reader can list. A
  # string put together from parts that say nothing by themselves is not seen.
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

    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.any?(trees)
      trees.any? { |tree| Trees.nodes(tree).any? { |node| strings(node).any? { changes?(_1) } } }
    end

    # The string that a literal writes, with a name in place of each part that
    # the text does not give: one of a class (`class #{name}`), and one of a
    # local.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.strings(node)
      case node
      when Prism::StringNode then [node.unescaped]
      when Prism::InterpolatedStringNode then %w[X x].map { |name| node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : name }.join }
      else []
      end
    end
    private_class_method :strings

    # Whether the text parses and holds a statement that may change a class.
    #: (String) -> bool
    def self.changes?(text)
      text = text.scrub
      return false unless text.match?(WORDS)

      parsed = Trees.parse(text)
      parsed.success? && Trees.nodes(parsed.value).any? do |node|
        case node
        when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::DefNode then true
        when Prism::CallNode then AT_THE_TOP.include?(node.name) || (!node.receiver.nil? && CHANGES.include?(node.name))
        else false
        end
      end
    end
    private_class_method :changes?
  end
end
