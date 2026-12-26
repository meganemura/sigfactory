# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # Whether the written text of an ERB page may be left for the Ruby it
  # compiles to, where a rule asks who defines `raise` or `fail`. Ruby reads
  # `% raise ` in `<% raise TypeError unless Order === order %>` as the string
  # "raise", so such a tag took the types from every exit that raises. The
  # written text also shows code that a page prints for another file to load,
  # and a tag may cut a name in it (`:rai<%= "s" %>e`). So the text is left
  # only for a page that says nothing outside its tags, in an app that shows
  # no way to run code it has made. It knows Prism and nothing of files.
  module PrintedCode
    TAG = /<%(?!%).*?(?:%>|\z)/m #: Regexp
    OPENS = /<%-?\s*(?:raise|fail)\b/ #: Regexp

    # Whether a page has such a tag and says nothing outside its tags.
    #: (String) -> bool
    def self.guard?(text) = text.match?(OPENS) && text.gsub(TAG, "").strip.empty?

    # What runs a file, what runs a string, and what may write a Ruby file
    # that an autoloader finds.
    LOADERS = %i[load require require_relative autoload].freeze #: Array[Symbol]
    EVALS = %i[eval instance_eval class_eval module_eval].freeze #: Array[Symbol]
    WRITERS = %i[open cp copy copy_file copy_stream mv move rename ln link symlink install].freeze #: Array[Symbol]
    KERNELS = [nil, "self", "Kernel", "::Kernel", "Object", "::Object"].freeze #: Array[String?]
    # The calls that put the path of a file together.
    PATHS = %i[root join expand_path dirname to_s __dir__].freeze #: Array[Symbol]

    # Whether a text of the app may run code that the texts do not hold. A
    # form this does not know counts as a run where it hands a loader on.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.run?(texts)
      texts.each_value.any? do |text|
        nodes = [Trees.of(text).value] #: Array[Prism::Node]
        nodes.any? do |node|
          nodes.concat(node.compact_child_nodes)
          runs?(node) || (node.is_a?(Prism::CallNode) && call?(node, texts))
        end
      end
    end

    # A name of a loader as a value, what compiles a text, or the list of
    # folders that `require` looks in.
    #: (Prism::Node) -> bool
    def self.runs?(node)
      case node
      when Prism::SymbolNode, Prism::StringNode then (LOADERS + EVALS).include?(node.unescaped.scrub.to_sym)
      when Prism::ConstantReadNode, Prism::ConstantPathNode then node.name == :InstructionSequence
      when Prism::GlobalVariableReadNode then %i[$LOAD_PATH $: $-I $" $LOADED_FEATURES].include?(node.name)
      else false
      end
    end
    private_class_method :runs?

    # Whether the options of a render hold a template that code has made.
    #: (Prism::Node) -> bool
    def self.inline?(node)
      node.is_a?(Prism::KeywordHashNode) && node.elements.any? { _1.is_a?(Prism::AssocNode) && _1.key.slice.match?(/\A:?inline:?\z/) }
    end
    private_class_method :inline?

    # @rbs node: Prism::CallNode
    # @rbs texts: Hash[String, String]
    #: (Prism::CallNode, Hash[String, String]) -> bool
    def self.call?(node, texts)
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      return false if given.empty?

      first = given.fetch(0)
      name = node.name
      # They are private methods of Kernel, so another receiver answers with
      # a method of its own, as `Page.load(ordered)` and `params.require(:id)`.
      if LOADERS.include?(name) then KERNELS.include?(node.receiver&.slice) && !held?(name, given.fetch(-1), texts)
      elsif EVALS.include?(name) then !written?(first)
      elsif name == :new then %w[ERB ::ERB].include?(node.receiver&.slice) || given.any? { ruby_file?(_1) }
      elsif %i[write binwrite].include?(name) then ruby_file?(first) && given.drop(1).none? { _1.is_a?(Prism::ConstantReadNode) || written?(_1) }
      elsif WRITERS.include?(name) then given.any? { ruby_file?(_1) }
      elsif %i[render render_to_string].include?(name) then given.any? { inline?(_1) }
      else false
      end
    end
    private_class_method :call?

    # Whether what a loader is given is a file of the texts, a library's by
    # its name, or a gem's own command.
    # @rbs name: Symbol
    # @rbs given: Prism::Node
    # @rbs texts: Hash[String, String]
    #: (Symbol, Prism::Node, Hash[String, String]) -> bool
    def self.held?(name, given, texts)
      return true if given.is_a?(Prism::CallNode) && given.name == :bin_path && given.receiver&.slice == "Gem"

      if name == :require || name == :autoload
        # `require "rails_ext/#{name}"` finds a file in a folder of its own.
        start = given.is_a?(Prism::InterpolatedStringNode) ? given.parts.first : given
        return true if start.is_a?(Prism::StringNode) && start.unescaped.scrub.match?(start.equal?(given) ? %r{\A[^./~]} : %r{\A\w[\w-]*/})
      end

      nodes = [given] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      said = nodes.filter_map { _1.unescaped.scrub if _1.is_a?(Prism::StringNode) }
      return false unless said.size == 1 && nodes.all? { !_1.is_a?(Prism::CallNode) || PATHS.include?(_1.name) }
      return false if nodes.any? { [Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode].include?(_1.class) }

      file = said.fetch(0).sub(%r{\A(?:\.\.?/)+}, "")
      ["", ".rb"].any? { |ending| texts.each_key.any? { |one| one == "#{file}#{ending}" || one.end_with?("/#{file}#{ending}") } }
    end
    private_class_method :held?

    private_class_method :call?

    # Whether the text shows the code that runs, a name in it left out.
    #: (Prism::Node) -> bool
    def self.written?(node)
      return true if node.is_a?(Prism::StringNode)

      node.is_a?(Prism::InterpolatedStringNode) && node.parts.any? { _1.is_a?(Prism::StringNode) && _1.unescaped.scrub.match?(/\w/) }
    end
    private_class_method :written?

    # Whether a value names a file of Ruby.
    #: (Prism::Node) -> bool
    def self.ruby_file?(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.any? do |one|
        nodes.concat(one.compact_child_nodes)
        one.is_a?(Prism::StringNode) && one.unescaped.scrub.match?(/\.(?:rb|rake|ru|jbuilder|builder|erb)\z/)
      end
    end
    private_class_method :ruby_file?
  end
end
