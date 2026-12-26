# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../trees"

module Sigfactory
  # The layouts that the texts name. A mailer and a controller look a layout
  # up in one folder, so either kind may take a file made for the other, and
  # its variables are then the ones of both. It is pure: the texts in, the
  # names out, each with the class that says it. It knows Prism and nothing of
  # files or the booted app.
  module LayoutNames
    # A layout named in a text.
    Found = Data.define(
      :owner, #: String? -- the class around it, nil where another object may take it, as in a module
      :name #: String? -- the file under layouts/, nil where a value gives it
    )

    WORD = :layout #: Symbol
    # What Action View calls for the layout of a page.
    ANSWERS = %i[_layout action_has_layout?].to_set.freeze #: Set[Symbol]
    FOLDER = %r{\A/?layouts/} #: Regexp

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[Found]
    def self.read(texts)
      texts.each_value.flat_map { |text| text.scrub.match?(/layout|template_path/) ? walk(Trees.of(text).value, [], true) : [] }.uniq
    end

    # The name of a layout's file without its folder.
    # @rbs name: String
    #: (String) -> String
    def self.plain(name) = name.sub(FOLDER, "")

    # The layout that a class takes where it names none: the one of its own
    # path.
    # @rbs owner: String
    #: (String) -> String
    def self.implied(owner)
      owner.delete_prefix("::").sub(/Controller\z/, "").gsub("::", "/").gsub(/([A-Z\d]+)([A-Z][a-z])/, '\1_\2').gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs open: bool -- whether another class than the one around may take what is said here
    #: (Prism::Node, Array[String], bool) -> Array[Found]
    def self.walk(node, nesting, open)
      owner = "::#{nesting.join("::")}" unless open
      found = [] #: Array[Found]
      case node
      when Prism::ClassNode, Prism::ModuleNode
        nesting += [node.constant_path.slice.delete_prefix("::")]
        open = node.is_a?(Prism::ModuleNode)
      when Prism::DefNode then found << Found.new(owner:, name: nil) if ANSWERS.include?(node.name)
      # `render(template: "layouts/site")` takes the file for a page.
      when Prism::StringNode, Prism::SymbolNode then found << Found.new(owner: nil, name: plain(node.unescaped.scrub)) if node.unescaped.scrub.match?(/#{FOLDER}./)
      when Prism::InterpolatedStringNode then found << Found.new(owner: nil, name: nil) if node.parts.first.then { _1.is_a?(Prism::StringNode) && _1.unescaped.scrub.match?(FOLDER) }
      when Prism::AssocNode
        found.concat(named(node.value, owner)) if word?(node.key)
        # `mail(template_path: "layouts", template_name: "site")`.
        found << Found.new(owner: nil, name: nil) if word?(node.key, "template_path") && !elsewhere?(node.value)
      when Prism::CallNode
        first = node.arguments&.arguments&.first
        on = node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode) ? owner : nil
        if ClosedWorld::SENDS.include?(node.name)
          found << Found.new(owner: on, name: nil) if first && word?(first)
        elsif node.name == WORD && first
          found.concat(named(first, on))
        end
      end
      found + node.compact_child_nodes.flat_map { walk(_1, nesting, open) }
    end

    # @rbs node: Prism::Node
    # @rbs word: String
    #: (Prism::Node, ?String) -> bool
    def self.word?(node, word = WORD.to_s) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && node.unescaped.scrub == word

    # Whether the text names a folder that holds no layout.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.elsewhere?(node) = (node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode)) && !"#{node.unescaped.scrub}/".match?(FOLDER)

    # A symbol names a method, which may give any name.
    # @rbs value: Prism::Node
    # @rbs owner: String?
    #: (Prism::Node, String?) -> Array[Found]
    def self.named(value, owner)
      case value
      when Prism::TrueNode, Prism::FalseNode, Prism::NilNode then []
      when Prism::StringNode then [Found.new(owner:, name: plain(value.unescaped.scrub))]
      else [Found.new(owner:, name: nil)]
      end
    end

    private_class_method :walk, :word?, :elsewhere?, :named
  end
end
