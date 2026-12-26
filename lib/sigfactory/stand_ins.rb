# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "names/given_names"
require_relative "trees"

module Sigfactory
  # Pure: the texts of an app and the classes whose objects answer `is_a?`
  # for themselves (Facts#stand_ins) in, whether the app's code may make such
  # an object out. A text may write less than the whole name of a class, so
  # the first and the last part of it decide, wherever they stand.
  #
  # Three things that spell a name make no object. A string that is no Ruby,
  # as a script for the browser that says `new Promise`, runs nowhere here. A
  # comment does not run. And `JbuilderTemplate.prepend(Bounded)` only gives a
  # class more methods, as long as no body in Bounded hands out self.
  #
  # An object that a gem makes by itself is out of sight. It knows Prism and
  # nothing of Steep, Rails, or files.
  module StandIns
    # A constant's name, or one part of it.
    CONSTANT = /\b[A-Z]\w*/ #: Regexp

    # The calls on self that give self, or what holds it, to someone.
    GIVES = [*GivenNames::KEEPERS, :binding, :lambda, :proc].to_set.freeze #: Set[Symbol]

    # @rbs texts: Hash[String, String]
    # @rbs classes: Array[String]
    #: (Hash[String, String], Array[String]) -> bool
    def self.named?(texts, classes)
      spelled = texts.each_value.with_object(Set.new) { |text, found| found.merge(text.scrub.scan(CONSTANT)) } #: Set[untyped]
      classes = classes.select { |name| ends(name).all? { spelled.include?(_1) } }
      return false if classes.empty?

      quiet = quiet(texts)
      code = texts.each_value.with_object(Set.new) { |text, found| found.merge(names(text, quiet)) } #: Set[String]
      classes.any? { |name| ends(name).all? { code.include?(_1) } }
    end

    #: (String) -> Array[String]
    def self.ends(name) = name.split("::").values_at(0, -1).compact
    private_class_method :ends

    # The names of the constants that a text reads or writes as code, or all
    # that it spells where it is no Ruby.
    # @rbs text: String
    # @rbs quiet: Set[String]
    #: (String, Set[String]) -> Set[String]
    def self.names(text, quiet)
      parsed = Trees.parse(text)
      return text.scrub.scan(CONSTANT).to_set(&:to_s) unless parsed.success?

      found = Set.new #: Set[String]
      nodes = parsed.value.statements.body.reject { |each| each.is_a?(Prism::CallNode) && mixes?(each, quiet) } #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
          name = node.name
          found << name.to_s if name
        when Prism::StringNode, Prism::SymbolNode, Prism::XStringNode then found.merge(quoted(node.unescaped, quiet))
        when Prism::InterpolatedStringNode, Prism::InterpolatedXStringNode, Prism::InterpolatedSymbolNode
          found.merge(quoted(node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : "given" }.join, quiet))
        end
      end
      found
    end
    private_class_method :names

    # The names in a string: those of the code that it is, where something
    # runs it, and all of them where it holds a template.
    # @rbs text: String
    # @rbs quiet: Set[String]
    #: (String, Set[String]) -> Set[String]
    def self.quoted(text, quiet)
      none = Set.new #: Set[String]
      return none unless text.scrub.match?(CONSTANT)

      text.include?("<%") || Prism.parse_success?(text) ? names(text, quiet) : none
    end
    private_class_method :quoted

    # Whether a statement of the file only mixes modules into a class, each of
    # which is known to keep self.
    # @rbs node: Prism::CallNode
    # @rbs quiet: Set[String]
    #: (Prism::CallNode, Set[String]) -> bool
    def self.mixes?(node, quiet)
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      constant?(node.receiver) && %i[include prepend].include?(node.name) && node.block.nil? && !given.empty? &&
        given.all? { |each| each.is_a?(Prism::ConstantReadNode) && quiet.include?(each.name.to_s) }
    end
    private_class_method :mixes?

    #: (Prism::Node?) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
    private_class_method :constant?

    # The modules that the texts write at the top of a file alone, and whose
    # bodies nowhere hand out self: no `self`, and no call that gives it.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def self.quiet(texts)
      quiet = Set.new #: Set[String]
      loud = Set.new #: Set[String]
      texts.each_value do |text|
        next unless text.match?(/\bmodule\b|\b[A-Z]\w*\s*(?:\|\|)?=/)

        nodes = [[Trees.parse(text).value, true]] #: Array[[Prism::Node, bool]]
        nodes.each do |node, top|
          case node
          when Prism::ModuleNode then (top && node.constant_path.is_a?(Prism::ConstantReadNode) && keeps_self?(node.body) ? quiet : loud) << node.name.to_s
          when Prism::ClassNode, Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantTargetNode then loud << node.name.to_s
          end
          inside = top && (node.is_a?(Prism::ProgramNode) || node.is_a?(Prism::StatementsNode))
          node.compact_child_nodes.each { nodes << [_1, inside] }
        end
      end
      quiet - loud
    end
    private_class_method :quiet

    # Whether a body is defs alone, none of which hands out self.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.keeps_self?(body)
      nodes = [body].compact #: Array[Prism::Node]
      nodes.none? do |node|
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::SelfNode, Prism::ModuleNode, Prism::ClassNode, Prism::SingletonClassNode then true
        when Prism::CallNode then node.receiver.nil? && (GIVES.include?(node.name) || ClosedWorld::MIXERS.include?(node.name))
        else false
        end
      end
    end
    private_class_method :keeps_self?
  end
end
