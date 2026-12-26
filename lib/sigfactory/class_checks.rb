# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "names/held_constants"
require_relative "trees"

module Sigfactory
  # What a test of a value's class says of the value where the test held, as
  # after `raise TypeError unless User === user`: that every run which goes
  # on has a User there. It is pure: the texts of the app, the names of its
  # classes, and what the booted app says of them in; the class that a test
  # settles out. Needs asks it where a body goes on after a test, so the
  # class is a demand on the callers, as an interface is: another value may
  # still come, and the method then raises. It reads a line that is there,
  # and nothing here writes one.
  #
  # Two kinds of test count. `User === user` runs a method of the class, so
  # it holds where Ruby's own Module#=== answers for User. `user.is_a?(User)`
  # and `user.nil?` run a method of the value, which may say anything. They
  # count where no text of the app names a class whose objects answer for
  # themselves, and stand on PREMISE beside that.
  #
  # The class is the one that Ruby finds from the def: in the bodies written
  # around it, and then at the top, where the booted app says that no module
  # above the class holds another constant of the name, and no text may put
  # one there or give the constant another value. Any other name says
  # nothing. It knows Prism and nothing of Steep, Rails, or files.
  class ClassChecks
    # What a check that asks the value takes for granted.
    PREMISE = "no gem hands the app an object that answers is_a? with a class that is not its own, or nil? with true though it is not nil" #: String

    # The questions about its class that a value answers itself.
    ASKS = %i[is_a? kind_of?].freeze #: Array[Symbol]

    # Those, and the one that nil answers with true.
    QUESTIONS = [*ASKS, :nil?].freeze #: Array[Symbol]

    # The last names of the classes that an object of Active Support's says
    # it is one of when asked: a TimeWithZone a Time, a Duration its number's.
    PASSES = %w[Time Date DateTime Integer Float Rational Complex BigDecimal Numeric Comparable].to_set.freeze #: Set[String]

    # Nil among the classes that a test leaves.
    NIL = "nil" #: String

    # The classes of nil, true, and false, which a signature writes otherwise.
    VALUES = %w[NilClass TrueClass FalseClass].freeze #: Array[String]

    # A text that changes which class a constant holds, while a test runs.
    CHANGED = /\b(?:stub_const|remove_const)\b/ #: Regexp

    # @rbs @texts: Hash[String, String]
    # @rbs @own: Set[String]
    # @rbs @known: ^(String) -> bool
    # @rbs @apart: Set[String]
    # @rbs @shadowed: Set[String]
    # @rbs @parameters: ^(String) -> Integer
    # @rbs @equal: bool
    # @rbs @negation: bool
    # @rbs @asked: Array[Symbol]
    # @rbs @nesting: Hash[String, Hash[Integer, Array[String]]]
    # @rbs @held: HeldConstants?
    # @rbs @late: Set[String]?
    # @rbs @changed: bool?

    # @rbs texts: Hash[String, String] -- every text of the app
    # @rbs own: Set[String] -- the classes and modules of the app that the booted app holds
    # @rbs known: ^(String) -> bool -- whether a signature declares a class or a module at the top of that name
    # @rbs apart: Array[String] -- those whose `===` is not Ruby's own, or takes any object
    # @rbs shadowed: Array[String] -- the names at the top that a class of the app may find in a module above it first
    # @rbs inside: Array[String] -- each constant of a module that a name at the top has too, by its full name there
    # @rbs later: Set[String]? -- the last names of the modules that code run after the boot mixes in, nil for any
    # @rbs parameters: ^(String) -> Integer -- how many type parameters a class has
    # @rbs equal: bool -- whether no code of the app gives a class or a module a `===`
    # @rbs negation: bool -- whether the app leaves boolean negation alone
    # @rbs asked: Array[Symbol] -- the tests that count of those that the value answers itself
    #: (Hash[String, String] texts, own: Set[String], known: ^(String) -> bool, apart: Array[String], shadowed: Array[String], ?inside: Array[String], ?later: Set[String]?, ?parameters: ^(String) -> Integer, ?equal: bool, ?negation: bool, ?asked: Array[Symbol]) -> void
    def initialize(texts, own:, known:, apart:, shadowed:, inside: [], later: Set.new, parameters: ->(_) { 0 }, equal: true, negation: true, asked: QUESTIONS)
      @texts = texts
      @own = own
      @known = known
      @apart = apart.to_set
      # A module that comes in later is above the class then.
      brought = inside.filter_map do |full|
        *, holder, name = full.split("::")
        name if later.nil? || later.include?(holder.to_s)
      end #: Array[String]
      @shadowed = (shadowed + brought).to_set
      @parameters = parameters
      @equal = equal
      @negation = negation
      @asked = asked
      @nesting = {}
      @held = nil
      @late = nil
      @changed = nil
    end

    # What is sure of a value where a condition came out true, or false: each
    # entry holds the types of which the value has one.
    # @rbs path: String
    # @rbs definition: Prism::DefNode -- the def the condition stands in
    # @rbs condition: Prism::node
    # @rbs truth: bool
    # @rbs &holds: (Prism::node) -> bool -- whether a node reads the value
    #: (String, Prism::DefNode, Prism::node, bool) { (Prism::node) -> bool } -> Array[Array[String]]
    def told(path, definition, condition, truth, &holds)
      case condition
      when Prism::ParenthesesNode
        inner = ClassChecks.inner(condition)
        inner ? told(path, definition, inner, truth, &holds) : []
      when Prism::AndNode, Prism::OrNode
        left = told(path, definition, condition.left, truth, &holds)
        right = told(path, definition, condition.right, truth, &holds)
        # Both sides came out so, or one of them did.
        condition.is_a?(Prism::AndNode) == truth ? left + right : left.product(right).map { |one, other| one | other }
      when Prism::CallNode
        receiver = condition.receiver
        return @negation && receiver ? told(path, definition, receiver, !truth, &holds) : [] if condition.name == :! && condition.arguments.nil?

        type = truth ? tested(path, definition, condition, &holds) : nil
        type ? [[type]] : []
      else []
      end
    end

    # Whether a condition only asks locals and variables for their classes,
    # so no code of anyone's runs in it but the answers.
    # @rbs condition: Prism::node?
    #: (Prism::node?) -> bool
    def self.plain?(condition)
      case condition
      when Prism::ParenthesesNode then plain?(inner(condition))
      when Prism::AndNode, Prism::OrNode then plain?(condition.left) && plain?(condition.right)
      when Prism::CallNode then (condition.name == :! && condition.arguments.nil? && plain?(condition.receiver)) || !test(condition).nil?
      else false
      end
    end

    # Whether a statement only raises where a value is not of some class, and
    # else does nothing.
    # @rbs node: Prism::node
    #: (Prism::node) -> bool
    def self.guard?(node)
      case node
      when Prism::UnlessNode then return false unless node.else_clause.nil?
      when Prism::IfNode then return false unless node.subsequent.nil?
      else return false
      end
      body = node.statements&.body || [] #: Array[Prism::node]
      call = body.first
      plain?(node.predicate) && body.one? && call.is_a?(Prism::CallNode) && call.name == :raise && call.receiver.nil? && call.block.nil? &&
        (call.arguments&.arguments || []).all? { |each| constant?(each) || each.is_a?(Prism::StringNode) }
    end

    # What the defs of some texts ask values themselves, for a caller that
    # says which types stand on PREMISE. It goes by names alone, so it may
    # say yes of a type that needs no premise, and never no of one that does.
    class Asked
      # One def: where it is, the last names of the classes it asks values
      # for, with nil for `nil?`, each beside the name of the value, and the
      # methods it calls.
      Row = Data.define(:path, :line, :name, :parameters, :asks, :calls) #: untyped

      # @rbs @rows: Array[untyped]
      # @rbs @takers: Hash[String?, Set[String]]

      # @rbs texts: Hash[String, String]
      #: (Hash[String, String]) -> void
      def initialize(texts)
        @takers = {}
        @rows = texts.flat_map do |path, text|
          ClassChecks.below(Trees.of(text).value).filter_map { row(path, _1) if _1.is_a?(Prism::DefNode) }
        end
      end

      # Whether a parameter's types may stand on what a value answers: in its
      # def, on the parameter or a local, or in a method that the def may hand
      # it on to.
      # @rbs path: String
      # @rbs line: Integer -- where the def starts
      # @rbs parameter: String
      # @rbs types: Array[String]
      #: (String, Integer, String, Array[String]) -> bool
      def leans?(path, line, parameter, types)
        names = [nil, *types.filter_map { _1[/\A::([\w:]+)/, 1]&.split("::")&.last }] #: Array[String?]
        @rows.select { _1.path == path && _1.line == line }.any? do |row|
          names.any? do |name|
            row.asks.any? { |value, asked| asked == name && (value == parameter || !row.parameters.include?(value)) } || row.calls.any? { takers(name).include?(_1) }
          end
        end
      end

      private

      # The names of the methods that ask a value for a class, or call one
      # that does.
      #: (String?) -> Set[String]
      def takers(name)
        @takers[name] ||= begin
          found = @rows.select { |row| row.asks.any? { _1.last == name } }.to_set(&:name)
          loop do
            more = @rows.reject { found.include?(_1.name) }.select { |row| row.calls.any? { found.include?(_1) } }
            break found if more.empty?

            found.merge(more.map(&:name))
          end
        end
      end

      # A parameter that the def writes may hold another one's value.
      #: (String, Prism::DefNode) -> untyped
      def row(path, definition)
        inside = ClassChecks.below(definition)
        calls = inside.filter_map { _1 if _1.is_a?(Prism::CallNode) } #: Array[Prism::CallNode]
        written = inside.filter_map { _1.name.to_s if _1.is_a?(Prism::LocalVariableWriteNode) }
        parameters = definition.parameters&.slice.to_s.scan(/[a-z_]\w*/).flatten - written
        asks = calls.reject { _1.name == :=== }.filter_map { ClassChecks.test(_1) }.map { |value, constant| [value.slice, constant&.slice&.split("::")&.last] }
        Row.new(path:, line: definition.location.start_line, name: definition.name.to_s, parameters:, asks:, calls: calls.map { _1.name == :new ? "initialize" : _1.name.to_s })
      end
    end

    # A node and all the ones in it.
    # @rbs node: Prism::node
    #: (Prism::node) -> Array[Prism::node]
    def self.below(node)
      found = [node] #: Array[Prism::node]
      found.each { found.concat(_1.compact_child_nodes) }
    end

    # The value that a call tests and the constant it is held against, which
    # is nil for `x.nil?`. nil where the call is no such test.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> [Prism::node, Prism::node?]?
    def self.test(call)
      given = call.arguments&.arguments || [] #: Array[Prism::node]
      receiver = call.receiver
      return nil if receiver.nil? || !call.block.nil?

      if call.name == :nil? then [receiver, nil] if given.empty? && read?(receiver) && !call.safe_navigation?
      elsif !given.one? then nil
      elsif call.name == :=== then [given.fetch(0), receiver] if constant?(receiver) && read?(given.fetch(0)) && !call.safe_navigation?
      elsif ASKS.include?(call.name) then [receiver, given.fetch(0)] if read?(receiver) && constant?(given.fetch(0))
      end
    end

    # @rbs node: Prism::node
    #: (Prism::node) -> bool
    def self.read?(node) = node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::InstanceVariableReadNode)

    # @rbs node: Prism::node?
    #: (Prism::node?) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || (node.is_a?(Prism::ConstantPathNode) && (node.parent.nil? || constant?(node.parent)))

    # The one expression in a pair of parentheses.
    # @rbs node: Prism::ParenthesesNode
    #: (Prism::ParenthesesNode) -> Prism::node?
    def self.inner(node)
      body = node.body
      body.body.first if body.is_a?(Prism::StatementsNode) && body.body.one?
    end

    private

    # The type of the value where a test held, nil where it says nothing.
    # @rbs path: String
    # @rbs definition: Prism::DefNode
    # @rbs call: Prism::CallNode
    # @rbs &holds: (Prism::node) -> bool
    #: (String, Prism::DefNode, Prism::CallNode) { (Prism::node) -> bool } -> String?
    def tested(path, definition, call, &holds)
      value, constant = ClassChecks.test(call)
      return nil if value.nil? || !holds.call(value) || (call.name == :=== ? !@equal : !@asked.include?(call.name)) || refined?(path)
      return NIL if constant.nil?

      name = resolved(path, definition, constant.slice)
      return nil if name.nil? || (call.name != :=== && PASSES.include?(name.split("::").last.to_s))
      return NIL if name == VALUES.first
      return nil if @apart.include?(name) || VALUES.include?(name)

      size = @parameters.call(name)
      size.zero? ? "::#{name}" : "::#{name}[#{Array.new(size, "untyped").join(", ")}]"
    end

    # The full name of the class that a constant holds in a def, nil where
    # the texts and the booted app do not settle it.
    # @rbs path: String
    # @rbs definition: Prism::DefNode
    # @rbs written: String
    #: (String, Prism::DefNode, String) -> String?
    def resolved(path, definition, written)
      name = written.delete_prefix("::")
      around = nesting(path)[definition.location.start_offset] || []
      return nil if around.empty? || !around.all? { @own.include?(_1) } || held.held?(name) || changed?

      head, *rest = name.split("::")
      # A class of that name that only a text shows may be there by the time
      # the line runs.
      return nil if late.any? { |each| each.split("::").last == head }

      base = around.find { @own.include?("#{_1}::#{head}") } unless written.start_with?("::")
      return nil if base.nil? && !written.start_with?("::") && @shadowed.include?(head.to_s)

      full = [*base, head, *rest].join("::")
      parts = full.split("::")
      # A constant that a text writes is another one, or the class itself.
      return nil if parts.each_with_index.any? { |part, at| (found = held.writes[part]) && found != [parts.take(at + 1).join("::")] }

      full if @own.include?(full) || @known.call(full)
    end

    # The names of the bodies around each def of a text, by the place of the
    # def, innermost first.
    # @rbs path: String
    #: (String) -> Hash[Integer, Array[String]]
    def nesting(path)
      @nesting[path] ||= begin
        found = {} #: Hash[Integer, Array[String]]
        queue = [[Trees.of(@texts.fetch(path, "")).value, []]] #: Array[[Prism::node, Array[String]]]
        while (entry = queue.pop)
          node, around = entry
          found[node.location.start_offset] = around if node.is_a?(Prism::DefNode)
          around = [ClassChecks.opened(node, around), *around] if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
          node.compact_child_nodes.each { queue << [_1, around] }
        end
        found
      end
    end

    # @rbs node: Prism::ClassNode | Prism::ModuleNode
    # @rbs around: Array[String]
    #: (Prism::ClassNode | Prism::ModuleNode, Array[String]) -> String
    def self.opened(node, around)
      name = node.constant_path.slice
      name.start_with?("::") || around.empty? ? name.delete_prefix("::") : "#{around.first}::#{name}"
    end

    # The classes and modules that a text opens and the booted app does not
    # hold.
    #: () -> Set[String]
    def late
      @late ||= @texts.each_value.with_object(Set.new) do |text, found|
        next unless text.match?(/\b(?:class|module)\b/)

        queue = [[Trees.of(text).value, []]] #: Array[[Prism::node, Array[String]]]
        while (entry = queue.pop)
          node, around = entry
          if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
            around = [ClassChecks.opened(node, around), *around]
            name = around.fetch(0)
            # A class inside another one is there only where the boot made it.
            found << name unless @own.include?(name) || (!name.include?("::") && @known.call(name))
          end
          node.compact_child_nodes.each { queue << [_1, around] }
        end
      end
    end

    # Whether a file may use a refinement, which can change what a test runs.
    # @rbs path: String
    #: (String) -> bool
    def refined?(path) = @texts.fetch(path, "").match?(/\busing\b/)

    #: () -> bool
    def changed?
      changed = @changed
      changed = @changed = @texts.each_value.any? { _1.match?(CHANGED) } if changed.nil?
      changed
    end

    #: () -> HeldConstants
    def held = @held ||= HeldConstants.new(@texts.values.map { Trees.of(_1).value })
  end
end
