# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "facts"
require_relative "specs"

module Sigfactory
  # The constants a file gets by its own `require`. A Gemfile can keep a gem
  # out of the boot (`require: false`), and a file such as db/seeds.rb then
  # requires it itself: the booted app does not hold the constant, and the
  # file does. So a constant the checker cannot find is no finding below a
  # require, at the top of the same file, that brings it.
  #
  # The constant is not declared for the project, because app/ does not
  # require it, and the same name there fails when it runs. Which constants
  # a require brings is what Reflect saw in a process of its own
  # (`Facts#required_constants`).
  #
  # It is pure: a text, the facts, and a diagnostic in. It knows Prism and
  # nothing of Steep or files.
  class RequiredConstants
    UNKNOWN = "Ruby::UnknownConstant" #: String

    # The files a text requires by a literal name at its top, each with the
    # line of the first such require. A block or a condition around it may
    # not run, so one there is none.
    # @rbs text: String
    #: (String) -> Hash[String, Integer]
    def self.requires(text)
      return {} unless text.include?("require")

      program = Prism.parse(text).value
      found = {} #: Hash[String, Integer]
      program.statements.body.each do |statement|
        next unless statement.is_a?(Prism::CallNode)

        kind, feature = Specs.required(statement)
        found[feature] ||= statement.location.start_line if feature && kind == :require
      end
      found
    end

    # @rbs @facts: Facts
    # @rbs @text: ^(String) -> String?
    # @rbs @files: Hash[String, [Hash[String, Integer], Hash[[Integer, Integer], String]]]

    # text gives a file's text by its path from the root.
    # @rbs facts: Facts
    # @rbs &text: (String) -> String?
    #: (Facts) { (String) -> String? } -> void
    def initialize(facts, &text)
      @facts = facts
      @text = text
      @files = {}
    end

    # Whether the diagnostic is of a constant that a require above it
    # brings.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def brought?(diagnostic)
      return false unless diagnostic.id == UNKNOWN

      requires, names = @files[diagnostic.path] ||= read(@text.call(diagnostic.path) || "")
      name = names[[diagnostic.line, diagnostic.column]] or return false
      requires.any? { |feature, line| line < diagnostic.line && @facts.required_constants.fetch(feature, []).include?(name) }
    end

    private

    # @rbs text: String
    #: (String) -> [Hash[String, Integer], Hash[[Integer, Integer], String]]
    def read(text)
      requires = RequiredConstants.requires(text)
      names = {} #: Hash[[Integer, Integer], String]
      written(Prism.parse(text).value, names) unless requires.empty?
      [requires, names]
    end

    # Each constant a text names, whole and as written, by where it starts
    # and by where each further name of its path stands: the checker points
    # at the first name it cannot find.
    # @rbs node: Prism::Node
    # @rbs names: Hash[[Integer, Integer], String]
    # @rbs whole: String?
    #: (Prism::Node, Hash[[Integer, Integer], String], ?String?) -> void
    def written(node, names, whole = nil)
      case node
      when Prism::ConstantReadNode
        names[[node.location.start_line, node.location.start_character_column]] = whole || node.slice
      when Prism::ConstantPathNode
        whole ||= node.slice
        [node.location, node.name_loc].each { names[[_1.start_line, _1.start_character_column]] = whole }
        parent = node.parent
        written(parent, names, whole) if parent
      else
        node.compact_child_nodes.each { written(_1, names) }
      end
    end
  end
end
