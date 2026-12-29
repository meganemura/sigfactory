# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../trees"

module Sigfactory
  # The refusals of a call in the condition of a controller's macro:
  #
  #     class OrdersController < ApplicationController
  #       caches_page :index, if: -> { params[:page].blank? }
  #     end
  #
  # A library's macro hands its `if:` on to a callback of Rails, which runs it
  # on the controller. The checker knows that of the callbacks alone, so in
  # any other macro it reads the lambda on the class, which answers no
  # `params`.
  #
  # The text does not say what the macro does with the lambda. But a class
  # that does not answer the call raises each time the lambda runs, so where
  # the class refuses it and a controller answers it, the controller is what
  # it runs on. `written` gives the text with the lambda's body run on a
  # controller, and the checker says of that text what is left: a call that
  # neither answers stays refused.
  #
  # Rails itself runs two more on the controller, whose type no signature of a
  # lambda says: the one `layout` takes, and the one `rescue_from` takes as
  # `with:`. Either may take a parameter. A mailer runs the lambda of any key
  # of its `default` on itself, as in `default from: -> { sender }`.
  #
  # A block that the class methods of a concern hand to `define_method` is one
  # more: the class that extends itself with them makes the method, so the
  # block runs on an object of that class, and the checker reads it on the
  # module.
  #
  # It is pure: a text and the diagnostics in. It knows Prism and nothing of
  # Steep, files, or Rails.
  class ConditionSelf
    REFUSED = /\AType `singleton\((::[^`()]+)\)` does not have method `([^`]+)`/ #: Regexp
    ON_MODULE = /\AType `self` does not have method `/ #: Regexp
    CONDITIONS = %w[if unless].freeze #: Array[String]

    # The names that Rails gives a lambda under, by the macro.
    HANDLERS = { rescue_from: ["with"] }.freeze #: Hash[Symbol, Array[String]]

    # The macro that takes a lambda under any key.
    DEFAULTS = :default #: Symbol

    # A lambda: where its body starts and ends.
    Condition = Data.define(
      :from, #: Integer
      :to, #: Integer
      :default #: bool
    )

    # @rbs @text: String
    # @rbs @found: Array[[Condition, String, Array[Diagnostic]]]

    # @rbs diagnostic: Diagnostic
    # @rbs controllers: Set[String] -- each with `::` in front
    #: (Diagnostic, Set[String]) -> bool
    def self.may?(diagnostic, controllers)
      return true if diagnostic.message.match?(ON_MODULE)

      owner = REFUSED.match(diagnostic.message)&.[](1) or return false
      controllers.include?(owner)
    end

    # refused holds the diagnostics that may stand on it, all of this text, and
    # extended a class that extends itself with each module, by its name.
    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    # @rbs extended: Hash[String, String]
    # @rbs mailers: Set[String]
    #: (String, Array[Diagnostic], ?extended: Hash[String, String], ?mailers: Set[String]) -> void
    def initialize(text, refused, extended: {}, mailers: Set.new)
      @text = text
      starts = [0] #: Array[Integer]
      text.each_line { starts << (starts.fetch(-1) + _1.bytesize) }
      lines = text.lines
      conditions = [] #: Array[Condition]
      find(Trees.parse(text).value, conditions)
      within = lambda do |condition|
        refused.select do |row|
          at = starts.fetch(row.line - 1) + lines.fetch(row.line - 1, "")[0, row.column].to_s.bytesize
          at.between?(condition.from, condition.to)
        end
      end #: ^(Condition) -> Array[Diagnostic]
      @found = conditions.filter_map do |condition|
        rows = within.call(condition)
        owners = rows.filter_map { REFUSED.match(_1.message)&.[](1) }.uniq
        [condition, owners.fetch(0), rows] if owners.one? && (!condition.default || mailers.include?(owners.fetch(0)))
      end
      return if extended.empty?

      defining(Trees.parse(text).value, "", nil) do |condition, holder|
        owner = extended[holder] or next
        rows = within.call(condition).select { _1.message.match?(ON_MODULE) }
        @found << [condition, owner, rows] if rows.any?
      end
    end

    # The text the checker is to read, or nil where it holds no such call.
    #: () -> String?
    def written
      return if @found.empty?

      bytes = @text.b
      @found.sort_by { |condition,| -condition.from }.each do |condition, owner, _|
        bytes.insert(condition.to, "}")
        bytes.insert(condition.from, "#{owner}.new.instance_exec{")
      end
      bytes.force_encoding(@text.encoding)
    end

    # The refusals that the checker takes back once it reads that text. All of
    # a lambda stay where one does, since it runs on one object.
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic]) -> Array[Diagnostic]
    def gone(after)
      left = after.to_set { [_1.line, name(_1)] }
      @found.flat_map do |_, _, rows|
        rows.any? { left.include?([_1.line, name(_1)]) } ? [] : rows
      end
    end

    private

    # The blocks of `define_method` in the class methods of a concern, each
    # with the module that Ruby keeps those in.
    # @rbs node: Prism::Node
    # @rbs nesting: String
    # @rbs holder: String?
    # @rbs &block: (Condition, String) -> void
    #: (Prism::Node, String, String?) { (Condition, String) -> void } -> void
    def defining(node, nesting, holder, &block)
      case node
      when Prism::ModuleNode
        nesting = "#{"#{nesting}::" unless nesting.empty?}#{node.constant_path.slice.delete_prefix("::")}"
        holder = nesting
      when Prism::ClassNode, Prism::SingletonClassNode then return
      when Prism::CallNode
        body = node.block
        if body.is_a?(Prism::BlockNode) && node.receiver.nil?
          holder = "#{nesting}::ClassMethods" if node.name == :class_methods
          # A block in this one runs on the same object.
          return yield(Condition.new(from: (body.parameters || body.opening_loc).then { _1.is_a?(Prism::Location) ? _1.end_offset : _1.location.end_offset }, to: body.closing_loc.start_offset, default: false), holder) if node.name == :define_method && holder
        end
      end
      node.compact_child_nodes.each { defining(_1, nesting, holder, &block) }
    end

    # The method that a refusal names, whatever type it names with it.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String
    def name(diagnostic) = diagnostic.message[/does not have method `([^`]+)`/, 1] || diagnostic.message

    # The lambdas that a call on the class itself takes as `if:` or `unless:`,
    # in the body of a class or in a method of the class.
    # @rbs node: Prism::Node
    # @rbs found: Array[Condition]
    #: (Prism::Node, Array[Condition], ?Symbol?) -> void
    def find(node, found, executed = nil)
      if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
        executed = nil
        if (body = node.body).is_a?(Prism::StatementsNode)
          definitions = body.body.filter_map { _1 if _1.is_a?(Prism::DefNode) }.select { _1.name == DEFAULTS && _1.receiver.is_a?(Prism::SelfNode) }
          executed = executed_keyword(definitions.fetch(0)) if definitions.one?
        end
      end
      return if node.is_a?(Prism::DefNode) && !node.receiver.is_a?(Prism::SelfNode)

      if (node.is_a?(Prism::CallNode) && node.receiver.nil?) || node.is_a?(Prism::SuperNode)
        name = node.name if node.is_a?(Prism::CallNode)
        first = node.arguments&.arguments&.first
        layout = condition_of(first, true) if name == :layout && first
        found << layout if layout
        handlers = HANDLERS.fetch(name, []) if name
        options = node.arguments&.arguments&.last
        if options.is_a?(Prism::KeywordHashNode)
          options.elements.each do |pair|
            next unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode)

            handler = name == DEFAULTS || handlers&.include?(key.unescaped) || false
            condition = condition_of(pair.value, handler, name == DEFAULTS && key.unescaped != executed.to_s) if handler || CONDITIONS.include?(key.unescaped)
            found << condition if condition
          end
        end
      end
      node.compact_child_nodes.each { find(_1, found, executed) }
    end

    # A custom default can explicitly run a keyword on a fresh instance.
    # Calling the proc directly would preserve its original receiver.
    #: (Prism::DefNode) -> Symbol?
    def executed_keyword(definition)
      body = definition.body
      return unless body.is_a?(Prism::StatementsNode) && body.body.one?
      call = body.body.first
      return unless call.is_a?(Prism::CallNode) && call.name == :instance_exec
      owner = call.receiver
      return unless owner.is_a?(Prism::CallNode) && owner.name == :new && !owner.receiver && !owner.block
      return unless (block = call.block).is_a?(Prism::BlockArgumentNode) && (read = block.expression).is_a?(Prism::LocalVariableReadNode)

      read.name if definition.parameters&.keywords&.any? { _1.is_a?(Prism::RequiredKeywordParameterNode) && _1.name == read.name }
    end

    # @rbs node: Prism::Node
    # @rbs given: bool -- whether a lambda with a parameter counts
    # @rbs default: bool
    #: (Prism::Node, bool, ?bool) -> Condition?
    def condition_of(node, given, default = false)
      held = node.is_a?(Prism::CallNode) && node.receiver.nil? && %i[proc lambda].include?(node.name) ? node.block : node
      return unless (held.is_a?(Prism::LambdaNode) || held.is_a?(Prism::BlockNode)) && held.body
      return unless held.parameters.nil? || (given && held.is_a?(Prism::LambdaNode))

      Condition.new(from: held.opening_loc.end_offset, to: held.closing_loc.start_offset, default:)
    end
  end
end
