# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "given_names"

module Sigfactory
  # Says which refusals of a def's own block, handed on as `&block`, rest on
  # nothing the code shows.
  #
  # The signatures give every method an optional block, since Ruby lets every
  # method take one and the text does not say whether it must. A checker then
  # reads the block as one that may be nil, and refuses it where the method it
  # is handed to needs one. When every call of the method that the texts show
  # gives a block, that nil comes from sigfactory's own `?` and from no call,
  # so the refusal is not the app's. Writing the block as required was
  # refused: a call the texts do not show would then be held to a claim that
  # nobody made.
  #
  # A name that the caller says a signature declares is left alone: the app
  # may have written the `?` itself, and a library may call a method of a name
  # it knows with no block. So is a name that a symbol or a string spells, one
  # that no call uses, and a block the def gives another value.
  #
  # It is pure: diagnostics and texts in, an answer out. It knows Prism, and
  # nothing of Steep, files, or Rails.
  class GivenBlocks
    ID = "Ruby::BlockTypeMismatch" #: String

    # What a checker says of a block written `?{ (?) -> untyped }`. It is one
    # that takes and gives anything, so its nil is all there is to refuse.
    REFUSED = "Cannot pass a value of type `(^ -> untyped | nil)` as a block-pass-argument of type " #: String

    # The calls with no receiver that give a callable and never nil.
    CALLABLES = %i[method proc lambda].freeze #: Array[Symbol]

    # @rbs @files: Hash[String, String]
    # @rbs @others: Hash[String, String]
    # @rbs @declared: ^(String) -> bool
    # @rbs @trees: Hash[String, Prism::Node]?
    # @rbs @calls: Hash[Symbol, Array[Prism::CallNode]]
    # @rbs @spelled: Set[String]
    # @rbs @unread: Array[String]

    # Files are the checked texts by path, others the texts the check leaves
    # out, and declared says whether a signature names a method.
    #: (Hash[String, String], Hash[String, String], ^(String) -> bool) -> void
    def initialize(files, others, declared)
      @files = files
      @others = others
      @declared = declared
      @calls = {}
      @spelled = Set.new
      @unread = []
      @trees = nil
    end

    # Whether the diagnostic refuses a block only for a nil that no call the
    # texts show can give.
    #: (Diagnostic) -> bool
    def explains?(diagnostic)
      return false unless diagnostic.id == ID && diagnostic.message.start_with?(REFUSED)

      tree = trees[diagnostic.path] or return false
      method = taker(tree, diagnostic.line, diagnostic.column, nil) or return false
      name = method.name.to_s
      return false if @declared.call(name) || @spelled.include?(name) || @unread.any? { _1.match?(/(?<!\w)#{Regexp.escape(name)}(?!\w)/) }

      calls = @calls.fetch(method.name, [])
      !calls.empty? && calls.all? { given?(_1.block) }
    end

    private

    # The def whose own block is handed on at the place, as long as nothing
    # else in the def writes the block's name.
    #: (Prism::Node, Integer, Integer, Prism::DefNode?) -> Prism::DefNode?
    def taker(node, line, column, method)
      method = node if node.is_a?(Prism::DefNode)
      if node.is_a?(Prism::BlockArgumentNode) && node.location.start_line == line && node.location.start_column == column
        own = method&.parameters&.block or return nil
        handed = node.expression
        return handed ? nil : method unless (name = own.name)

        return handed.is_a?(Prism::LocalVariableReadNode) && handed.name == name && GivenNames.bindings(method, name) == 1 ? method : nil
      end
      node.compact_child_nodes.each { |child| taker(child, line, column, method)&.then { return _1 } }
      nil
    end

    #: (Prism::Node?) -> bool
    def given?(block)
      return true if block.is_a?(Prism::BlockNode)
      return false unless block.is_a?(Prism::BlockArgumentNode)

      value = block.expression
      value.is_a?(Prism::SymbolNode) || value.is_a?(Prism::LambdaNode) ||
        (value.is_a?(Prism::CallNode) && value.receiver.nil? && CALLABLES.include?(value.name))
    end

    # The checked files' trees. Reading them, and the other texts, waits for
    # the first refusal of a block, since most apps have none.
    #: () -> Hash[String, Prism::Node]
    def trees
      @trees ||= begin
        @others.each_value { |text| read(text) }
        @files.transform_values { |text| read(text) }.compact
      end
    end

    # A text Ruby cannot parse, such as a template, is kept as it is: a name
    # it holds may be a call.
    #: (String) -> Prism::Node?
    def read(text)
      parsed = Prism.parse(text)
      unless parsed.success?
        @unread << text
        return nil
      end
      pending = [parsed.value] #: Array[Prism::Node]
      while (node = pending.pop)
        case node
        when Prism::CallNode then (@calls[node.name] ||= []) << node
        when Prism::SymbolNode, Prism::StringNode then @spelled << node.unescaped
        end
        pending.concat(node.compact_child_nodes)
      end
      parsed.value
    end
  end
end
