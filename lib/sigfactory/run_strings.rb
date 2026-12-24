# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "conversions"
require_relative "outline"

module Sigfactory
  # Which strings of the texts may run as code. Nearly every sentence is
  # valid Ruby, as `"include all the files"` is, so a reader that takes each
  # string for code finds calls that no one wrote.
  #
  # A string runs where a text hands it to `eval` and its kind. One that
  # stands elsewhere may still reach such a call: any of them where the call
  # is given a value that is not written there, and where it is given a text
  # with a hole, as `class_eval "def #{name} = 1"`, those that make code of
  # that text when they fill the hole. A string with an ERB tag always counts,
  # since a template may be made of it. A library may run a string it is
  # handed, and no text says so: the caller gets every string, and decides what
  # it takes from one that no text runs.
  #
  # Pure: texts in, trees out. It knows Prism and nothing of Steep, Rails, or
  # files.
  class RunStrings
    # The calls that run a string, which is their first argument.
    RUNNERS = %i[eval instance_eval class_eval module_eval].freeze #: Array[Symbol]

    # @rbs @open: bool
    # @rbs @frames: Array[Array[String?]]
    # @rbs @handed: Set[Prism::Node]


    # The trees of the texts, each with what it is: :text, or of a string that
    # a text may run (:run) or that none runs (:said).
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[[Prism::ProgramNode, Symbol]]
    def self.trees(texts) = new.trees(texts)

    #: () -> void
    def initialize
      @open = false
      @frames = [] #: Array[Array[String?]]
      @handed = Set.new.compare_by_identity #: Set[Prism::Node]
    end

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Array[[Prism::ProgramNode, Symbol]]
    def trees(texts)
      found = texts.each_value.map { |text| [Prism.parse(text).value, :text] } #: Array[[Prism::ProgramNode, Symbol]]
      waiting = found.flat_map { |tree, _| strings(tree) } #: Array[[Prism::Node, String]]
      loop do
        run, waiting = waiting.partition { |node, code| runs?(node, code) }
        break if run.empty?

        inside = run.map { |_, code| [Prism.parse(code).value, :run] } #: Array[[Prism::ProgramNode, Symbol]]
        found.concat(inside)
        waiting.concat(inside.flat_map { |tree, _| strings(tree) })
      end
      waiting.each do |_, code|
        tree = Prism.parse(code).value
        found << [tree, :said]
        waiting.concat(strings(tree))
      end
      found
    end

    private

    # The strings of a tree, with their code. What the tree hands to a runner
    # is noted on the way.
    # @rbs tree: Prism::ProgramNode
    #: (Prism::ProgramNode) -> Array[[Prism::Node, String]]
    def strings(tree)
      found = [] #: Array[[Prism::Node, String]]
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        note(node)
        code = Outline.code(node)
        found << [node, code] if code&.match?(/\W/)
      end
      found
    end

    # @rbs node: Prism::Node
    # @rbs code: String
    #: (Prism::Node, String) -> bool
    def runs?(node, code)
      return true if @open || @handed.include?(node) || code.include?("<%")

      @frames.any? do |frame|
        frame.each_index.any? { |hole| frame[hole].nil? && Prism.parse_success?(frame.each_with_index.map { |part, i| part || (i == hole ? code : "__computed") }.join) }
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def note(node)
      case node
      when Prism::CallNode then given(node) if RUNNERS.include?(node.name)
      # The name of a runner, for a send to take.
      when Prism::SymbolNode, Prism::StringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedStringNode
        said = Conversions.pattern(node).gsub(Conversions::COMPUTED, ".*")
        @open ||= said.match?(/[a-z]{2}/) && RUNNERS.any? { _1.to_s.match?(/\A#{said}\z/m) }
      when Prism::AliasMethodNode then @open ||= RUNNERS.any? { |name| node.old_name.slice.include?(name.to_s) }
      when Prism::ConstantReadNode, Prism::ConstantPathNode then @open ||= node.name == :InstructionSequence
      end
    end

    # What a runner is handed: a string written there, one with holes, or a
    # value that may be any string.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> void
    def given(call)
      code = call.arguments&.arguments&.first or return
      nodes = [code] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        @handed << node
      end
      case code
      when Prism::StringNode then nil
      when Prism::InterpolatedStringNode then @frames << parts(code)
      else @open = true
      end
    end

    # The text of a string with holes, nil for each hole.
    # @rbs string: Prism::InterpolatedStringNode
    #: (Prism::InterpolatedStringNode) -> Array[String?]
    def parts(string)
      string.parts.flat_map do |part|
        case part
        when Prism::StringNode then [part.unescaped.scrub]
        when Prism::InterpolatedStringNode then parts(part)
        else [nil]
        end
      end
    end
  end
end
