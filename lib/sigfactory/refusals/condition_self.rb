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
      :singleton, #: bool
      :installed_name, #: String?
      :block_line #: Integer?
    )

    # @rbs @text: String
    # @rbs @found: Array[[Condition, Array[String], Array[Diagnostic]]]

    # @rbs diagnostic: Diagnostic
    # @rbs controllers: Set[String] -- each with `::` in front
    #: (Diagnostic, Set[String]) -> bool
    def self.may?(diagnostic, controllers)
      return true if diagnostic.message.match?(ON_MODULE)

      owner = REFUSED.match(diagnostic.message)&.[](1) or return false
      controllers.include?(owner)
    end

    # refused holds the diagnostics that may stand on it, all of this text, and
    # extended all classes that extend themselves with each module.
    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    # @rbs extended: Hash[String, Array[String]]
    #: (String, Array[Diagnostic], ?extended: Hash[String, Array[String]], ?installed: Hash[String, Set[String]], ?blocks: Hash[Integer, Set[String]]) -> void
    def initialize(text, refused, extended: {}, installed: {}, blocks: {})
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
        [condition, owners, rows] if owners.one?
      end
      return if extended.empty?

      claimed = Set.new #: Set[Diagnostic]
      defining(Trees.parse(text).value, "", nil, false) do |condition, holder|
        hosts = extended[holder] or next
        # A class can include the concern without invoking its installer.
        # Prefer the block Ruby installed. Older facts only give names.
        if !condition.singleton && (line = condition.block_line) && (owners = blocks[line]) && hosts.any? { owners.include?(_1) }
          hosts = hosts.select { owners.include?(_1) }
        elsif (name = condition.installed_name)
          known = hosts.select { |host| installed[host]&.include?(name) }
          hosts = known unless known.empty?
        end
        rows = within.call(condition).select { _1.message.match?(ON_MODULE) && !claimed.include?(_1) }
        claimed.merge(rows)
        @found << [condition, hosts, rows] if rows.any?
      end
    end

    # The text the checker is to read, or nil where it holds no such call.
    # Read the same body once per host. Keep shorter lists at their
    # first host so the same rows can be compared on each pass.
    # @rbs index: Integer
    #: (?Integer) -> String?
    def written(index = 0)
      return unless @found.any? { |_, hosts, _| hosts.size > index }

      bytes = @text.b
      edits = [] #: Array[[Integer, String]]
      @found.each do |condition, hosts, _|
        owner = hosts.fetch(index) { hosts.fetch(0) }
        edits << [condition.to, "}"]
        receiver = condition.singleton ? owner : "#{owner}.new"
        edits << [condition.from, "#{receiver}.instance_exec{"]
      end
      edits.sort_by { |offset, _| -offset }.each { |offset, content| bytes.insert(offset, content) }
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
    # @rbs inside: bool
    # @rbs &block: (Condition, String) -> void
    #: (Prism::Node, String, String?, bool) { (Condition, String) -> void } -> void
    def defining(node, nesting, holder, inside, &block)
      case node
      when Prism::ModuleNode
        nesting = "#{"#{nesting}::" unless nesting.empty?}#{node.constant_path.slice.delete_prefix("::")}"
        holder = nesting
        inside = false
      when Prism::DefNode
        return if node.receiver

        inside = true
      when Prism::ClassNode, Prism::SingletonClassNode then return
      when Prism::CallNode
        body = node.block
        if body.is_a?(Prism::BlockNode) && node.receiver.nil?
          if node.name == :class_methods
            holder = "#{nesting}::ClassMethods"
            inside = false
          end
          # A block in this one runs on the same object.
          if node.name == :define_method && holder
            first = node.arguments&.arguments&.first
            literal = first.unescaped if first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
            return unless inside || holder.end_with?("::ClassMethods")

            # An installed class method may itself install instance
            # methods. Give each diagnostic to its innermost block.
            defining(body, nesting, holder, true, &block) unless inside

            from = body.parameters&.location&.end_offset || body.opening_loc.end_offset
            return yield(Condition.new(from:, to: body.closing_loc.start_offset, singleton: !inside, installed_name: inside ? literal : nil, block_line: body.opening_loc.start_line), holder)
          end
        end
      end
      node.compact_child_nodes.each { defining(_1, nesting, holder, inside, &block) }
    end

    # The method that a refusal names, whatever type it names with it.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String
    def name(diagnostic) = diagnostic.message[/does not have method `([^`]+)`/, 1] || diagnostic.message

    # The lambdas that a call on the class itself takes as `if:` or `unless:`,
    # in the body of a class or in a method of the class.
    # @rbs node: Prism::Node
    # @rbs found: Array[Condition]
    #: (Prism::Node, Array[Condition]) -> void
    def find(node, found)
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
            condition = condition_of(pair.value, handler) if handler || CONDITIONS.include?(key.unescaped)
            found << condition if condition
          end
        end
      end
      node.compact_child_nodes.each { find(_1, found) }
    end

    # @rbs node: Prism::Node
    # @rbs given: bool -- whether a lambda with a parameter counts
    #: (Prism::Node, bool) -> Condition?
    def condition_of(node, given)
      held = node.is_a?(Prism::CallNode) && node.receiver.nil? && %i[proc lambda].include?(node.name) ? node.block : node
      return unless (held.is_a?(Prism::LambdaNode) || held.is_a?(Prism::BlockNode)) && held.body
      return unless held.parameters.nil? || (given && held.is_a?(Prism::LambdaNode))

      Condition.new(from: held.opening_loc.end_offset, to: held.closing_loc.start_offset, singleton: false, installed_name: nil, block_line: nil)
    end
  end
end
