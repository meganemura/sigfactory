# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "test_nils"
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
  # module. So is one in the body of a class, in the block of an iterator on a
  # list that stands there, as in `%w[red blue].each { |name| ... }`, where
  # the checker reads the class itself for self.
  #
  # And the block of `ActiveSupport.on_load(:active_record) { prepend Audited }`
  # runs on the class or module that loads under that name, which the booted
  # app shows. Implements says so in a note where the lines of the block have
  # room for one, and a block of one line has none.
  #
  # It is pure: a text and the diagnostics in. It knows Prism and nothing of
  # Steep, files, or Rails.
  class ConditionSelf
    REFUSED = /\AType `singleton\((::[^`()]+)\)` does not have method `([^`]+)`/ #: Regexp
    ON_MAIN = /\AType `::Object` does not have method `/ #: Regexp
    ON_MODULE = /\AType `self` does not have method `/ #: Regexp
    CONDITIONS = %w[if unless].freeze #: Array[String]

    # The names that Rails gives a lambda under, by the macro.
    HANDLERS = { rescue_from: ["with"] }.freeze #: Hash[Symbol, Array[String]]

    # The macro that takes a lambda under any key.
    DEFAULTS = :default #: Symbol

    # The iterators of a list that run their block as it is written.
    ITERATORS = %i[each each_key each_pair each_value each_with_index].freeze #: Array[Symbol]

    # A lambda: where its body starts and ends.
    Condition = Data.define(
      :from, #: Integer
      :to #: Integer
    )

    # @rbs @text: String
    # @rbs @found: Array[[Condition, String, Array[Diagnostic]]] -- a body, what Ruby runs it on, and what is refused in it
    # @rbs @listed: Set[Condition]

    # @rbs diagnostic: Diagnostic
    # @rbs controllers: Set[String] -- each with `::` in front
    #: (Diagnostic, Set[String]) -> bool
    def self.may?(diagnostic, controllers)
      return true if diagnostic.message.match?(ON_MODULE) || diagnostic.message.match?(ON_MAIN)

      owner = REFUSED.match(diagnostic.message)&.[](1) or return false
      controllers.include?(owner)
    end

    # A value that the checker knows as an object of the class. A call of
    # `new` with no arguments would be refused where the class asks for some.
    # @rbs owner: String
    #: (String) -> String
    def self.object(owner) = "(#{owner} === (sigfactory_self = (_ = nil)) ? sigfactory_self : ::Kernel.raise)"

    # refused holds the diagnostics that may stand on it, all of this text, and
    # extended a class that extends itself with each module, by its name, and
    # loaded what the block of each load hook runs on, by the hook's name.
    # @rbs text: String
    # @rbs refused: Array[Diagnostic]
    # @rbs extended: Hash[String, String]
    # @rbs loaded: Hash[String, String]
    #: (String, Array[Diagnostic], ?extended: Hash[String, String], ?loaded: Hash[String, String]) -> void
    def initialize(text, refused, extended: {}, loaded: {})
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
        [condition, ConditionSelf.object(owners.fetch(0)), rows] if owners.one?
      end
      hooked(Trees.parse(text).value, loaded) do |condition, base|
        rows = within.call(condition).select { _1.message.match?(ON_MAIN) }
        @found << [condition, base, rows] if rows.any?
      end
      @listed = Set.new
      each_defined(Trees.parse(text).value, "") do |condition, owner|
        rows = within.call(condition).select { _1.message.match?(ON_MODULE) }
        next if rows.empty?

        @found << [condition, ConditionSelf.object(owner), rows]
        @listed << condition
      end
      return if extended.empty?

      defining(Trees.parse(text).value, "", nil) do |condition, holder|
        owner = extended[holder] or next
        rows = within.call(condition).select { _1.message.match?(ON_MODULE) }
        @found << [condition, ConditionSelf.object(owner), rows] if rows.any?
      end
    end

    # Rails runs a configure block with the application as self. Only qualify
    # a bare config at the start of a statement's receiver chain. A block
    # nested inside may run with a different self.
    #: (String, Array[Diagnostic]) -> [String, Array[Diagnostic]]?
    def self.configured(text, rows)
      positions = {} #: Hash[[Integer, Integer], Integer]
      Trees.parse(text).value.statements.body.each do |node|
        next unless node.is_a?(Prism::CallNode) && node.name == :configure && !node.arguments
        next unless node.receiver&.slice&.delete_prefix("::") == "Rails.application"

        block = node.block
        next unless block.is_a?(Prism::BlockNode) && !block.parameters

        body = block.body
        next unless body.is_a?(Prism::StatementsNode)

        body.body.each do |statement|
          next unless statement.is_a?(Prism::CallNode)
          next unless statement.location.start_line == statement.location.end_line

          call = statement
          while (receiver = call.receiver).is_a?(Prism::CallNode)
            call = receiver
          end
          next unless call.name == :config && !call.receiver && !call.arguments && !call.block

          loc = call.location
          positions[[loc.start_line, loc.start_character_column]] = loc.start_offset
        end
      end
      selected = rows.select { positions.key?([_1.line, _1.column]) }
      return if selected.empty?

      bytes = text.b
      selected.map { positions.fetch([_1.line, _1.column]) }.uniq.sort.reverse_each { bytes.insert(_1, "::Rails.application.") }
      written = bytes.force_encoding(text.encoding)
      [written, selected] if Prism.parse_success?(written)
    end

    # The text the checker is to read, or nil where it holds no such call.
    #: () -> String?
    def written
      return if @found.empty?

      bytes = @text.b
      @found.sort_by { |condition,| -condition.from }.each do |condition, target, _|
        # A body may have a `rescue` of its own, which braces do not take.
        bytes.insert(condition.to, " end ")
        bytes.insert(condition.from, " #{target}.instance_exec do ")
      end
      text = bytes.force_encoding(@text.encoding)
      # The checker refuses nothing in a text that is no Ruby.
      text if Prism.parse_success?(text)
    end

    # The refusals that the checker takes back once it reads that text. All of
    # a lambda stay where one does, since it runs on one object, and where the
    # checker now refuses something it could not see before, as the misspelled
    # call in `label.upcse`. A value that may be nil in a lambda of a macro is
    # not counted, since a lambda there is mostly a test of it. In a method that
    # `define_method` makes from a list, anything the checker says keeps the
    # refusals: no later pass sees what stands behind them.
    # @rbs after: Array[Diagnostic]
    # @rbs before: Array[Diagnostic] -- all of the file's as it is
    #: (Array[Diagnostic], ?Array[Diagnostic]) -> Array[Diagnostic]
    def gone(after, before = [])
      left = after.to_set { [_1.line, name(_1)] }
      said = before.to_set { [_1.line, name(_1)] }
      anew = after.reject { said.include?([_1.line, name(_1)]) }
      calls = anew.select { _1.id == "Ruby::NoMethod" && !TestNils.nil?(_1) }
      @found.flat_map do |condition, _, rows|
        lines = line_of(condition.from)..line_of(condition.to)
        shown = @listed.include?(condition) ? anew : calls
        rows.any? { left.include?([_1.line, name(_1)]) } || shown.any? { lines.cover?(_1.line) } ? [] : rows
      end
    end

    private

    # @rbs offset: Integer
    #: (Integer) -> Integer
    def line_of(offset) = @text.byteslice(0, offset).to_s.count("\n") + 1

    # The blocks of `define_method` in the block of such an iterator in the
    # body of a class, each with the class.
    # @rbs node: Prism::Node
    # @rbs nesting: String
    # @rbs &block: (Condition, String) -> void
    #: (Prism::Node, String) { (Condition, String) -> void } -> void
    def each_defined(node, nesting, &block)
      case node
      when Prism::ModuleNode, Prism::ClassNode
        path = node.constant_path.slice
        nesting = path.start_with?("::") ? path : "#{nesting}::#{path}"
        if node.is_a?(Prism::ClassNode) && (body = node.body).is_a?(Prism::StatementsNode)
          body.body.each { |statement| listed(statement) { yield(_1, nesting) } }
        end
      when Prism::DefNode, Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode then return
      end
      node.compact_child_nodes.each { each_defined(_1, nesting, &block) }
    end

    # The blocks of `define_method` right in the block that the statement
    # hands to an iterator of a list it writes out, or of a constant that is
    # written as one of a list is.
    # @rbs statement: Prism::Node
    # @rbs &block: (Condition) -> void
    #: (Prism::Node) { (Condition) -> void } -> void
    def listed(statement, &)
      return unless statement.is_a?(Prism::CallNode) && ITERATORS.include?(statement.name)

      list = statement.receiver
      return unless list.is_a?(Prism::ArrayNode) || list.is_a?(Prism::HashNode) || (list.is_a?(Prism::ConstantReadNode) && list.name.match?(/\A[A-Z][A-Z0-9_]*\z/))

      block = statement.block
      inner = block.body if block.is_a?(Prism::BlockNode)
      return unless inner.is_a?(Prism::StatementsNode)

      inner.body.each do |call|
        listed(call, &)
        body = call.block if call.is_a?(Prism::CallNode) && call.name == :define_method && call.receiver.nil?
        yield Condition.new(from: opened(body), to: body.closing_loc.start_offset) if body.is_a?(Prism::BlockNode)
      end
    end

    # Where the body of the block starts, behind its parameters.
    # @rbs body: Prism::BlockNode
    #: (Prism::BlockNode) -> Integer
    def opened(body) = (body.parameters&.location || body.opening_loc).end_offset

    # The blocks of ActiveSupport.on_load whose hook one class or module runs.
    # A def in one is for Implements, and a class or module is a self of its own.
    # @rbs node: Prism::Node
    # @rbs loaded: Hash[String, String]
    # @rbs &block: (Condition, String) -> void
    #: (Prism::Node, Hash[String, String]) { (Condition, String) -> void } -> void
    def hooked(node, loaded, &block)
      return if loaded.empty? || node.is_a?(Prism::DefNode)

      if node.is_a?(Prism::CallNode) && node.name == :on_load && node.receiver&.slice&.delete_prefix("::") == "ActiveSupport"
        hook = node.arguments&.arguments || []
        name = hook.first
        body = node.block
        # With `yield: true` the block takes the base and keeps its self.
        if hook.one? && name.is_a?(Prism::SymbolNode) && (base = loaded[name.unescaped]) && body.is_a?(Prism::BlockNode) && body.parameters.nil?
          return yield(Condition.new(from: body.opening_loc.end_offset, to: body.closing_loc.start_offset), base)
        end
      end
      node.compact_child_nodes.each { hooked(_1, loaded, &block) }
    end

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
          return yield(Condition.new(from: opened(body), to: body.closing_loc.start_offset), holder) if node.name == :define_method && holder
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

      Condition.new(from: held.opening_loc.end_offset, to: held.closing_loc.start_offset)
    end
  end
end
