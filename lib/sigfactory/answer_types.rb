# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "conversions"
require_relative "known_names"
require_relative "untyped_answers"

module Sigfactory
  # Decides which common names, such as `present?` and `to_s`, have a type
  # whoever answers them in one app, from what the booted app's libraries
  # hold (UntypedAnswers, asked by Reflect) and the app's own texts. Pure:
  # rows and texts in, types out. It knows Prism and nothing of files,
  # Rails, or a checker.
  module AnswerTypes
    # The libraries that work on a program from outside: they install its
    # gems, run its tasks, check its code, or drive its tests. A program that
    # calls one, as `Bundler.with_unbundled_env` does, takes none of the
    # objects that it keeps for itself, unless it names their class.
    TOOLS = %w[Bundler Capybara Gem IRB Minitest Parser Prism RBS RDoc Racc Rake RuboCop Selenium Steep Thor WebMock].to_set.freeze #: Set[String]

    # What is taken for granted where a body gives something else and no text
    # of the app names its class or its library.
    # `Sigfactory.does_not_hold` makes every such body count.
    PREMISE = "names that anything may answer: a call on a value sigfactory has no type for never reaches an object that gives another kind of value by that name, " \
      "unless the app's text names the class of the object or its library" #: String

    # The type of a call by each name whoever answers it, and why the other
    # names have none. rows is what the libraries of the booted app hold,
    # texts every Ruby text of the app by its path, and apart the paths of
    # the texts that no type is written for and that only run the others,
    # which are the tests that the check leaves out.
    #
    # A body of Ruby's core or of Rails counts always. One of another library
    # counts where a text names its class, or the library, whose methods may
    # give such an object. What is left is the premise of these types: an
    # object that gives something else, and that no text of the app names the
    # class or the library of, is asked none of these names by a call whose
    # receiver has no type. The bodies that are `apart` and those of TOOLS
    # stand under it too, until a text names their class. With `every`, the
    # premise is off and each body counts.
    # @rbs rows: Array[UntypedAnswers::Row]
    # @rbs texts: Hash[String, String]
    # @rbs apart: Array[String]
    # @rbs every: bool
    #: (Array[UntypedAnswers::Row], Hash[String, String], ?Array[String], ?every: bool) -> [Hash[String, String], Hash[String, String]]
    def self.of(rows, texts, apart = [], every: false)
      reasons = {} #: Hash[String, String]
      nils = {} #: Hash[String, String]
      raising = texts.find { |_, text| text.match?(/\b(?:def\s+(?:self\.)?|alias\s+|(?:define_method|define_singleton_method|alias_method)\W+)(?:raise|fail)\b/) }&.first
      return [{}, UntypedAnswers::GIVES.to_h { |name, _| [name, "#{raising} may write raise again"] }] if raising

      named = mentioned(texts.except(*apart))
      bare = texts.each_value.any? { _1.match?(UntypedAnswers::BARE) }
      count = lambda do |name, gives, place, without|
        names = name == UntypedAnswers::MISSING ? UntypedAnswers::GIVES.keys - UntypedAnswers::OBJECT - ["to_s"] + without : [name]
        names.each { (gives == UntypedAnswers::NIL && UntypedAnswers::GIVES[_1] == UntypedAnswers::BOOL ? nils : reasons)[_1] ||= place }
      end #: ^(String, String, String, Array[String]) -> void
      rows.each do |row|
        met = row.tops.any? { UntypedAnswers::ALWAYS.include?(_1) || (named.include?(_1) && !TOOLS.include?(_1)) }
        next unless every || named.include?(row.owner) || (met && row.gives != UntypedAnswers::APART)

        count.call(row.name, row.gives, "#{row.owner} (#{row.place})", row.bare)
      end
      texts = KnownNames.written(texts)
      texts.sort.each do |path, text|
        UntypedAnswers.open(text).each { count.call(_1.name, _1.gives == UntypedAnswers::NIL && _1.name != UntypedAnswers::MISSING ? UntypedAnswers::NIL : UntypedAnswers::OTHER, "#{path}:#{_1.line}", bare ? [*UntypedAnswers::OBJECT, "to_s"] : []) }
      end
      Conversions.strange(texts, [*UntypedAnswers::GIVES.keys, UntypedAnswers::MISSING]) { |node, name| UntypedAnswers::GIVES.key?(name) && settled?(node, name) }.each { |name, place| count.call(name, UntypedAnswers::OTHER, place, bare ? [*UntypedAnswers::OBJECT, "to_s"] : []) }
      types = UntypedAnswers::GIVES.except(*reasons.keys).to_h { |name, type| [name, nils.key?(name) ? "#{type}?" : type] }
      [types, reasons]
    end

    # Whether a call is a `define_method` under the name, which `open` reads.
    #: (Prism::CallNode, String) -> bool
    def self.settled?(node, name)
      UntypedAnswers::DEFINERS.include?(node.name.to_s) && node.block.is_a?(Prism::BlockNode) && UntypedAnswers.made(node, name, "").nil?
    end
    private_class_method :settled?

    # The names at the top of the constants that the texts read where the
    # value may go on. A call that is a statement of its own, as
    # `Vips.cache_max = 0`, gives nothing on unless it hands something to a
    # block. A class that a `rescue` names stands under its whole name, since
    # the object it catches is of that class.
    #: (Hash[String, String]) -> Set[String]
    def self.mentioned(texts)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        nodes = [Prism.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          case node
          when Prism::ConstantReadNode then found << node.name.to_s
          when Prism::ConstantPathNode
            name = node.slice.delete_prefix("::")
            top = UntypedAnswers.top(name)
            top.empty? ? nodes.concat(node.compact_child_nodes) : found.merge([top, name])
          when Prism::ProgramNode then nodes.concat(node.statements.body.flat_map { going_on(_1) })
          when Prism::StatementsNode
            *dropped, last = node.body
            nodes.concat(dropped.flat_map { going_on(_1) }, [last].compact)
          when Prism::RescueNode
            node.exceptions.each { found << _1.slice.delete_prefix("::") } if node.reference
            nodes.concat([node.statements, node.reference, node.subsequent].compact)
          else nodes.concat(node.compact_child_nodes)
          end
        end
      end
      found
    end

    # The parts of a statement whose value nothing takes that may still give
    # a value on.
    #: (Prism::Node) -> Array[Prism::Node]
    def self.going_on(node)
      return [node] unless node.is_a?(Prism::CallNode) && (node.receiver.is_a?(Prism::ConstantReadNode) || node.receiver.is_a?(Prism::ConstantPathNode))

      block = node.block
      block.is_a?(Prism::BlockNode) && (block.parameters.nil?) ? [node.arguments, block.body].compact : (block ? [node] : [node.arguments].compact)
    end
    private_class_method :going_on
  end
end
