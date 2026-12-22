# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "outline"

module Sigfactory
  # Where the app's code may give a name of a library's another value: a
  # constant another class, or a method another body. A type that names the
  # class of an object that a library makes stands on both: a body that
  # calls `Collector.new` finds the class by its last name in the module
  # the body is written in.
  #
  # It lists the ways to spell the name, not the calls that may take it,
  # since a list of those is never whole. A literal of the name anywhere is
  # one. A name the text computes is one only where a call that can write
  # it takes it, in code that runs after the boot: what ran before is in
  # what the booted app holds.
  #
  # Boundary: it is pure and knows Prism. The caller gives every Ruby text
  # of the app. It does not see a `def` of the name, a mixin, or a method
  # called by a computed name, which ClosedWorld and Redefined read, nor
  # code of a gem that runs after the boot, nor a file outside the app.
  module LateNames
    # The methods that give a constant another value or take it away. A
    # constant that is gone is looked up further out.
    CONSTANT_WRITERS = %w[const_set remove_const autoload].freeze #: Array[String]
    # The methods that give a method a body. ClosedWorld counts a method
    # called by a computed name, which may be any of these.
    DEFINERS = %w[define_method define_singleton_method alias_method].freeze #: Array[String]
    # The calls that run another by the name they are given first.
    SENDERS = %i[send public_send __send__ try try!].freeze #: Array[Symbol]
    # The calls that run a string as Ruby.
    EVALS = %i[eval instance_eval class_eval module_eval].freeze #: Array[Symbol]
    # The classes that run a string as Ruby.
    COMPILERS = %w[InstructionSequence ERB Erubi].freeze #: Array[String]
    # What stands for a value that a string interpolates. It reads as the
    # name of a constant, a method, or a variable.
    PUT = "Given__value" #: String

    # The place ("path:line") that may give the class's name another value,
    # or nil.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    #: (Hash[String, String], String) -> String?
    def self.constant(texts, name)
      *_, inside, last = name.split("::")
      place(texts) { |computed| Walk.new(last.to_s, CONSTANT_WRITERS, inside:, computed:) }
    end

    # The place that may give the method's name another body on an object,
    # besides the definitions that Redefined reads, or nil.
    # @rbs texts: Hash[String, String]
    # @rbs name: String
    #: (Hash[String, String], String) -> String?
    def self.method(texts, name) = place(texts) { |computed| Walk.new(name, DEFINERS, computed:) }

    # Whether a text that no parser here reads, such as a template that its
    # handler did not compile, holds one of the names or a writer's.
    # @rbs text: String
    # @rbs names: Array[String]
    #: (String, Array[String]) -> bool
    def self.named?(text, names) = text.match?(/\b(?:#{Regexp.union(names.map { _1.split("::").last.to_s } + CONSTANT_WRITERS + DEFINERS).source})\b/)

    # @rbs texts: Hash[String, String]
    # @rbs &walk: (bool) -> Walk
    #: (Hash[String, String]) { (bool) -> Walk } -> String?
    def self.place(texts, &walk)
      texts.sort.each do |path, text|
        line = yield(!path.match?(APART)).line(text, later: !path.match?(BOOTED))
        return "#{path}:#{line}" if line
      end
      nil
    end
    private_class_method :place

    # The files that the booted app ran: what the top of one or a class
    # body there does is in what the app holds.
    BOOTED = %r{\A(?:app|config)/} #: Regexp
    # The files of a process of their own, where the app serves nothing: the
    # tests, and the commands that load a gem's. A name they compute is not
    # held against the app, and one they write is.
    APART = %r{\A(?:test|spec|bin)/} #: Regexp

    # One reading of a text for one name. inside is the module that holds
    # a constant, nil for a method.
    class Walk
      # @rbs @last: String
      # @rbs @writers: Array[String]
      # @rbs @inside: String?
      # @rbs @computed: bool
      # @rbs @selectors: Set[Prism::Node]

      # computed says whether a name the text computes counts.
      # @rbs last: String
      # @rbs writers: Array[String]
      # @rbs inside: String?
      # @rbs computed: bool
      #: (String, Array[String], ?inside: String?, ?computed: bool) -> void
      def initialize(last, writers, inside: nil, computed: true)
        @last = last
        @writers = writers
        @inside = inside
        @computed = computed
        @selectors = Set.new.compare_by_identity
      end

      # The first line that may write the name. later says that the text
      # runs after the boot from its top, and defs that a `def` of the name
      # counts, as in a string, which only this class reads.
      # @rbs text: String
      # @rbs later: bool
      # @rbs defs: bool
      #: (String, later: bool, ?defs: bool) -> Integer?
      def line(text, later:, defs: false)
        result = Prism.parse(text)
        return unless result.success?

        found = [] #: Array[Integer]
        queue = [[result.value, later, nil]] #: Array[[Prism::Node, bool, String?]]
        while (entry = queue.pop)
          node, late, nesting = entry
          select(node) if node.is_a?(Prism::CallNode)
          found << node.location.start_line if names?(node) || writes?(node, nesting) || (defs && node.is_a?(Prism::DefNode) && node.name.to_s == @last) || (late && @computed && computed?(node))
          within = node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode) ? node.constant_path.slice.split("::").last : nesting
          # ERB::Util holds the escapes, which run nothing.
          next if node.is_a?(Prism::ConstantPathNode) && node.name == :Util && node.parent&.slice == "ERB"

          node.compact_child_nodes.each { queue << [_1, late || later?(node), within] }
        end
        found.min
      end

      private

      # Whether what the node holds runs when something calls it.
      #: (Prism::Node) -> bool
      def later?(node)
        case node
        when Prism::DefNode, Prism::LambdaNode then true
        when Prism::CallNode then node.block.is_a?(Prism::BlockNode) && !ClosedWorld::IMMEDIATE_BLOCKS.include?(node.name)
        else false
        end
      end

      # Keeps the name that a send takes first: writer? reads that call
      # whole.
      #: (Prism::CallNode) -> void
      def select(node)
        first = node.arguments&.arguments&.first
        @selectors << first if first && SENDERS.include?(node.name)
      end

      # A literal of the name, whoever takes it, or of a path that ends in
      # it, and a string of code that writes it.
      #: (Prism::Node) -> bool
      def names?(node)
        case node
        when Prism::SymbolNode, Prism::StringNode
          text = node.unescaped
          return false unless text.valid_encoding?

          text.split("::").last == @last || (text.include?(@last) && code?(text))
        when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::InterpolatedXStringNode
          text = node.parts.map { Outline.spelled(_1) || PUT }.join
          text.valid_encoding? && code?(text)
        else false
        end
      end

      # Whether the text, run as Ruby, may write the name.
      #: (String) -> bool
      def code?(text) = text.match?(/\W/) && !line(text, later: true, defs: true).nil?

      # An assignment to the constant: on a path, or in the module the
      # class is in.
      #: (Prism::Node, String?) -> bool
      def writes?(node, nesting)
        return false unless @inside

        case node
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode
          node.name.to_s == @last && nesting == @inside
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathAndWriteNode
          path?(node.target)
        when Prism::ConstantPathTargetNode then path?(node)
        else false
        end
      end

      # Whether the path may be the constant's: one that ends in its name,
      # unless what comes before is another constant.
      #: (Prism::ConstantPathNode | Prism::ConstantPathTargetNode) -> bool
      def path?(node)
        return false unless node.name.to_s == @last

        parent = node.parent
        case parent
        when Prism::ConstantReadNode, Prism::ConstantPathNode then parent.name.to_s == @inside
        else !parent.nil?
        end
      end

      # What may write a name the text does not give: a call
      # of a writer with a computed name, a string of code that the text
      # does not show, and the name of a method that does either, taken as a
      # value.
      #: (Prism::Node) -> bool
      def computed?(node)
        case node
        when Prism::SymbolNode, Prism::StringNode then !@selectors.include?(node) && (@writers + EVALS.map(&:to_s)).include?(node.unescaped)
        when Prism::ConstantReadNode, Prism::ConstantPathNode then COMPILERS.include?(node.name.to_s)
        when Prism::CallNode then writer?(node)
        else false
        end
      end

      #: (Prism::CallNode) -> bool
      def writer?(node)
        given = (node.arguments&.arguments || []).grep_v(Prism::KeywordHashNode)
        return false if given.empty?

        first = given.fetch(0)
        return open?(first) if @writers.include?(node.name.to_s)
        return !shown?(first) if EVALS.include?(node.name)
        return false unless SENDERS.include?(node.name)

        rest = given.drop(1)
        name = Outline.spelled(first)
        if name.nil? || name.include?(PUT)
          # A method called by a computed name is ClosedWorld's to count. Of
          # the constant's writers only remove_const takes one argument, and
          # it is private.
          return false unless @inside
          return true if first.is_a?(Prism::SplatNode) || rest.any?(Prism::SplatNode)

          return rest.size > (node.name == :public_send ? 1 : 0) && open?(rest.first)
        end

        @writers.include?(name) ? open?(rest.first) : EVALS.include?(name.to_sym) && !rest.empty? && !shown?(rest.first)
      end

      # Whether the text holds the code of a string, which names? reads. A
      # value the string interpolates reads as a name; Redefined says where
      # it may be more (the caller asks it).
      #: (Prism::Node?) -> bool
      def shown?(node)
        case node
        when Prism::StringNode then true
        when Prism::InterpolatedStringNode
          text = node.parts.map { Outline.spelled(_1) || PUT }.join
          text.valid_encoding? && Prism.parse(text).success?
        else false
        end
      end

      # Whether the text gives no name there, or one that a value put into
      # it may make this one.
      #: (Prism::Node?) -> bool
      def open?(node)
        case node
        when Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode then may_be?(node.parts.map { Outline.spelled(_1) || PUT }.join)
        else (name = Outline.spelled(node)).nil? || may_be?(name)
        end
      end

      #: (String) -> bool
      def may_be?(text) = text.include?(PUT) && /\A#{Regexp.escape(text).gsub(PUT, ".*")}\z/m.match?(@last)
    end
  end
end
