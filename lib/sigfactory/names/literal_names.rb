# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # Says whether a place that makes or calls a method by a computed name, as
  # `public_send(operation, path)` or a string of code with `#{name}` in it,
  # runs with names that the texts write out: the name is a parameter of the
  # def around it, and every call of that def in the texts hands a symbol or a
  # string there. `has_markdown :body` settles the name in has_markdown.
  #
  # Pure: the texts in, an answer for a place and the asked names out. It
  # lists what settles a name, so anything else leaves the place open. It
  # knows Prism and nothing of files, Rails, or the checker.
  class LiteralNames
    # @rbs @texts: Hash[String, String]
    # @rbs @trees: Hash[String, Array[Prism::Node]]

    # The methods that make a method, run a text, or call another by its name.
    MAKERS = %w[
      __send__ alias_method attr attr_accessor attr_reader attr_writer class_eval class_exec define_method define_singleton_method eval extend include instance_eval instance_exec
      instance_variable_set method module_eval module_exec prepend public_send refine remove_method send singleton_class try undef_method
    ].freeze #: Array[String]
    SENDS = %i[public_send send __send__].freeze #: Array[Symbol]
    EVALS = %i[class_eval instance_eval module_eval].freeze #: Array[Symbol]

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @texts = texts
      @trees = {} #: Hash[String, Array[Prism::Node]]
    end

    # Whether each call on the line that computes a name gets one that is
    # none of the asked ones and makes none of them.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs asked: Array[String]
    #: (String, Integer, Array[String]) -> bool
    def settled?(path, line, asked)
      nodes = tree(path)
      calls = nodes.filter_map { |node| node if node.is_a?(Prism::CallNode) && (node.message_loc || node.location).start_line == line && (SENDS + EVALS).include?(node.name) }
      calls = calls.reject { spelled(_1.arguments&.arguments&.first) }
      calls.any? && calls.all? { |call| call?(nodes, call, asked) }
    end

    private

    # @rbs nodes: Array[Prism::Node]
    # @rbs call: Prism::CallNode
    # @rbs asked: Array[String]
    #: (Array[Prism::Node], Prism::CallNode, Array[String]) -> bool
    def call?(nodes, call, asked)
      place = call.location
      defs = nodes.filter_map { |node| node if node.is_a?(Prism::DefNode) && node.location.start_offset <= place.start_offset && node.location.end_offset >= place.end_offset }
      around = defs.max_by { _1.location.start_offset } or return false
      given = call.arguments&.arguments&.first or return false
      parts = given.is_a?(Prism::InterpolatedStringNode) ? given.parts : [given]
      names = parts.filter_map { |part| part.is_a?(Prism::StringNode) ? nil : [read(part)] }.uniq.flatten #: Array[Symbol?]
      name = names.first
      return false if name.nil? || names.size != 1 || (SENDS.include?(call.name) ? given.is_a?(Prism::InterpolatedStringNode) : given.is_a?(Prism::LocalVariableReadNode))

      values = handed(around, name) or return false
      return (values & (MAKERS + asked + [around.name.to_s])).empty? if SENDS.include?(call.name)

      values.all? { |value| harmless?(parts.map { |part| part.is_a?(Prism::StringNode) ? part.unescaped : value }.join, asked) }
    end

    # The local that a computed name, or a part of one, is read from.
    # @rbs part: Prism::Node
    #: (Prism::Node) -> Symbol?
    def read(part)
      body = part.is_a?(Prism::EmbeddedStatementsNode) ? part.statements&.body || [] : [part]
      node = body.first
      node.name if body.one? && node.is_a?(Prism::LocalVariableReadNode)
    end

    # The symbols and strings that the calls of a def hand to a parameter,
    # nil where a call may hand it anything else.
    # @rbs node: Prism::DefNode
    # @rbs name: Symbol
    #: (Prism::DefNode, Symbol) -> Array[String]?
    def handed(node, name)
      place = node.parameters&.requireds&.index { _1.is_a?(Prism::RequiredParameterNode) && _1.name == name } or return
      return if EveryValue.nodes(node).any? { |each| each != node && KeptObjects.written(each) == name && !node.parameters&.requireds&.include?(each) }

      called = [] #: Array[Prism::CallNode]
      defs = 0
      @texts.each do |path, text|
        next unless text.include?(node.name.to_s)

        tree(path).each do |each|
          case each
          when Prism::DefNode then defs += 1 if each.name == node.name
          when Prism::SymbolNode, Prism::StringNode then return nil if spelled(each).to_s == node.name.to_s
          when Prism::CallNode then called << each if each.name == node.name
          end
        end
      end
      return if defs != 1

      values = called.map do |call|
        arguments = call.arguments&.arguments || []
        next if arguments.first(place + 1).any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

        spelled(arguments[place])
      end
      # With no call in the texts, whoever calls it is out of sight.
      values.any? && values.none?(&:nil?) ? values.compact.uniq : nil
    end

    # Whether a text of code makes no method by an asked name, and none by a
    # name that it computes itself.
    # @rbs text: String
    # @rbs asked: Array[String]
    #: (String, Array[String]) -> bool
    def harmless?(text, asked)
      result = Trees.parse(text)
      result.success? && EveryValue.nodes(result.value).none? do |node|
        case node
        when Prism::DefNode, Prism::CallNode then node.is_a?(Prism::DefNode) ? asked.include?(node.name.to_s) : MAKERS.include?(node.name.to_s)
        when Prism::SymbolNode, Prism::StringNode then asked.include?(spelled(node).to_s)
        when Prism::AliasMethodNode, Prism::UndefNode, Prism::ClassNode, Prism::SingletonClassNode, Prism::ModuleNode then true
        else false
        end
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def spelled(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

    # @rbs path: String
    #: (String) -> Array[Prism::Node]
    def tree(path) = @trees[path] ||= EveryValue.nodes(Trees.parse(@texts.fetch(path)).value)
  end
end
