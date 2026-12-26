# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # Pure: the texts of the libraries, the classes that the process holds, and
  # the names of some classes as the app writes them in, the name of every
  # class that may stand above one of them out. A def in the body of a class
  # runs on objects of that class and of the ones below it alone, so a call
  # there on its own self comes to a private method of the app only where the
  # class stands above the app's, or below it (LibraryCalls).
  #
  # No nesting is resolved: a written name stands for each class whose whole
  # name ends with it, which can only add a class. A name that no text and
  # no class of the process shows, one that a text gives a value, and a
  # superclass that a text computes say nothing, and then every class may
  # stand above.
  #
  # It knows no gem, no file, and no Rails.
  class ClassesAbove
    # Ruby puts these above each class.
    TOP = %w[Object BasicObject].freeze #: Array[String]

    # A class statement of a text, with the whole names that it may have, and
    # the superclass as written, nil where the text computes one.
    Statement = Data.define(
      :names, #: Array[String]
      :superclass, #: String?
      :computed #: bool
    )

    # The classes of the libraries, by last name, whose objects may be one of
    # the app's: a class that may stand above the app's own, or below it, as
    # a gem's controller below ApplicationController does. One whose name a
    # text gives a value, or whose superclass a text computes, may be any.
    class Related
      # @rbs @above: Set[String]
      # @rbs @own: Set[String]
      # @rbs @classes: ClassesAbove
      # @rbs @found: Hash[String, bool]

      # @rbs above: Set[String]
      # @rbs own: Set[String]
      # @rbs classes: ClassesAbove
      #: (Set[String], Set[String], ClassesAbove) -> void
      def initialize(above, own, classes)
        @above = above
        @own = own
        @classes = classes
        # Each class is an object of Class.
        @found = own.intersect?(%w[Class Module]) ? Hash.new(true) : {}
      end

      # @rbs host: String
      #: (String) -> bool
      def include?(host)
        found = @found[host]
        return found unless found.nil?

        @found[host] = @above.include?(host) || @classes.lasts([host], []).then { _1.nil? || _1.intersect?(@own) }
      end
    end

    # @rbs @texts: Enumerable[String]
    # @rbs @loaded: Hash[String, Array[String]]

    # What the answers took from the loaded classes: for each name that was
    # looked up, the classes that it may be. The same texts give the same
    # answers to a process that holds the same ones.
    attr_reader :looked_up #: Hash[String, Hash[String, Array[String]]]

    # Loaded gives, for each class that the process holds, the ones above
    # it: a class that C code or `Class.new` makes stands in no text.
    # @rbs texts: Enumerable[String]
    # @rbs loaded: Hash[String, Array[String]]
    #: (Enumerable[String], Hash[String, Array[String]]) -> void
    def initialize(texts, loaded)
      @texts = texts
      @loaded = loaded
      @looked_up = {}
    end

    # The classes of the process that a written name may be.
    # @rbs loaded: Hash[String, Array[String]]
    # @rbs written: String
    #: (Hash[String, Array[String]], String) -> Hash[String, Array[String]]
    def self.held(loaded, written) = loaded.select { |name, _| may_be?(written, name) }

    # The classes that may stand above one of the given names, themselves
    # among them, or nil for any class. A name that an app's text writes for
    # its own class says so (own), since no library has to show it.
    # @rbs names: Array[String]
    # @rbs own: Array[String]
    #: (Array[String], Array[String]) -> Set[String]?
    def of(names, own)
      found = Set.new(own.map { _1.delete_prefix("::") } + TOP) #: Set[String]
      asked = [] #: Array[String]
      # Ruby's own, which a class with no superclass written has. A library
      # may give `Object` alone to a class of its own.
      fresh = (names + own).uniq - TOP.map { "::#{_1}" }
      until fresh.empty?
        asked.concat(fresh)
        statements = statements(fresh.map { last(_1) }.uniq, fresh.flat_map { _1.split("::") }.uniq - [""]) or return
        further = [] #: Array[String]
        fresh.each do |name|
          written = statements.select { |each| each.names.any? { ClassesAbove.may_be?(name, _1) } }
          held = @looked_up[name] ||= ClassesAbove.held(@loaded, name)
          return if written.any?(&:computed) || (written.empty? && held.empty? && !own.include?(name))

          written.each { |each| found.merge(each.names) }
          # A class that the process holds shows all that stand above it.
          held.each { |each, above| found.merge([each, *above]) }
          further.concat(written.filter_map(&:superclass))
        end
        fresh = further.uniq - asked
      end
      found
    end

    # The same by the last name of each.
    # @rbs names: Array[String]
    # @rbs own: Array[String]
    #: (Array[String], Array[String]) -> Set[String]?
    def lasts(names, own) = of(names, own)&.to_set { last(_1) }

    # What is related to classes of the app, each given as a line of names
    # that ends with its own, with a `?` after one that no text of the app
    # opens (GivenNames.asked). A line of one name says that any class may
    # stand above, and then there is no answer.
    # @rbs lines: Array[Array[String]]
    #: (Array[Array[String]]) -> Related?
    def related(lines)
      return unless lines.all? { _1.size > 1 }

      asked, own = lines.flatten.uniq.partition { _1.end_with?("?") }
      above = lasts(asked.map { _1.delete_suffix("?") }, own)
      Related.new(above, lines.to_set { last(_1.last.to_s) }, self) if above
    end

    # Whether a class may be what a text writes by a name.
    # @rbs written: String
    # @rbs name: String
    #: (String, String) -> bool
    def self.may_be?(written, name)
      return written.delete_prefix("::") == name if written.start_with?("::")

      name == written || name.end_with?("::#{written}")
    end

    private

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # The class statements of these last names in the texts, or nil where a
    # text gives one of the parts a value, which may be any class or module.
    # @rbs names: Array[String]
    # @rbs parts: Array[String]
    #: (Array[String], Array[String]) -> Array[Statement]?
    def statements(names, parts)
      any = "(?:#{parts.map { Regexp.escape(_1) }.join("|")})"
      stands = Regexp.new("\\bclass\\s+(?:::)?(?:\\w+(?:::))*#{any}\\b|\\b#{any}[ \\t]*(?:,[^\\n=]*)?(?:\\|\\||&&)?=(?![=~>])|\\bconst_set\\b[^\\n]*\\b#{any}\\b".b, Regexp::NOENCODING)
      found = [] #: Array[Statement]
      @texts.each do |text|
        next unless text.b.match?(stands)

        nodes = [[Trees.parse(text).value, [""]]] #: Array[[Prism::Node, Array[String]]]
        nodes.each do |node, around|
          case node
          when Prism::ClassNode, Prism::ModuleNode
            path = node.constant_path.slice.gsub(/\s/, "")
            around = path.start_with?("::") ? [path.delete_prefix("::")] : (around + [""]).uniq.map { _1.empty? ? path : "#{_1}::#{path}" }
            if node.is_a?(Prism::ClassNode) && names.include?(node.name.to_s)
              superclass = node.superclass
              constant = superclass.is_a?(Prism::ConstantReadNode) || superclass.is_a?(Prism::ConstantPathNode)
              written = superclass.slice.gsub(/\s/, "") if superclass && constant
              found << Statement.new(names: around, superclass: written, computed: !superclass.nil? && (!constant || !written.to_s.match?(/\A(?:::)?[A-Z]/)))
            end
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
            return if parts.include?(node.name.to_s)
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
            return if parts.include?(node.target.name.to_s)
          when Prism::SymbolNode, Prism::StringNode
            return if text.include?("const_set") && parts.include?(node.unescaped)
          end
          node.compact_child_nodes.each { nodes << [_1, around] }
        end
      end
      found
    end
  end
end
