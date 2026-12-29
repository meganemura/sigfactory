# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "association_writes"
require_relative "next_values"
require_relative "parameters"
require_relative "trees"

module Sigfactory
  # Pure: a Ruby text and the calls the checker found in it in, the defs that
  # test a value with no type for a class, or for nil, where an object of
  # another class passes the test too out, with the lines of the calls and
  # instance variable writes in each. `v.is_a?(Time) ? v : 1` reads as
  # `Time | Integer`, and Time.current gives an ActiveSupport::TimeWithZone,
  # which says that it is a Time. Results leaves such a def untyped, and
  # Workspace a value written or passed on one of those lines.
  #
  # The whole def counts, whatever the value goes to: such tests are rare. A
  # test for nil is not, so it counts only where the def reads the value
  # again where the test says that it is nil. A value that the checker typed
  # keeps its type, since its class is known without the test, but for one
  # typed as a TimeWithZone or a Duration: the checker takes the branch where
  # `5.minutes.is_a?(Integer)` holds for one of an Integer.
  #
  # Which objects do so is read from Active Support (PASSES), and any class
  # counts where a text names another class of the booted app whose objects
  # answer `is_a?` for themselves (Facts#stand_ins), or gives a test itself.
  # It knows Prism and nothing of Steep or files.
  class ClassTests
    # The questions that Ruby asks the object.
    ASKS = %i[is_a? kind_of? instance_of?].freeze #: Array[Symbol]

    # The last names of the classes and modules that an object of another
    # class says it is one of: a TimeWithZone a Time, and a Duration what its
    # number is.
    PASSES = %w[Time Integer Float Rational BigDecimal Numeric Comparable NumericWithFormat].to_set.freeze #: Set[String]

    # Those whose own `===` says so too, which `when` and `in` ask.
    EQUALS = %w[Time].to_set.freeze #: Set[String]

    # The classes whose answers PASSES holds.
    READ = %w[ActiveSupport::TimeWithZone ActiveSupport::Duration].freeze #: Array[String]

    # The nodes whose text may be just a value's though they read nothing.
    SAID = [Prism::StatementsNode, Prism::ParametersNode, Prism::RequiredParameterNode].freeze #: Array[singleton(Prism::Node)]

    # A mock with nothing behind it. Asked for its class, it raises, but
    # where it is told to expect the question (TOLD).
    MOCK = /\bMinitest::Mock\.new(?:\(\s*\))?(?=\s*(?:$|[.;)}\]]))/ #: Regexp
    TOLD = /["':](?:is_a\?|kind_of\?|instance_of\?|nil\?)|\bexpect\b\s*\(?\s*[^:"'\s(]/ #: Regexp

    # A text of a project that nothing boots which may load Active Support.
    TIMED = /active_?(?:support|record|model|job|storage)|action_?(?:pack|view|controller|mailer|cable)|rails/i #: Regexp

    # The types that the checker writes for an object of one of them. A
    # TimeWithZone says of Time alone that it is one, and a Duration of
    # whatever its number is, a module of the app's own among them.
    ZONED = /::ActiveSupport::TimeWithZone\b/ #: Regexp
    LENGTH = /::ActiveSupport::Duration\b/ #: Regexp

    # A text that may hold such a test.
    MAY = /\b(?:is_a\?|kind_of\?|instance_of\?|nil\?|when|in)|===|=>/ #: Regexp

    # @rbs @any: bool
    # @rbs @equal: bool
    # @rbs @written: Set[String]
    # @rbs @scoped: Set[String]
    # @rbs @dynamic: bool
    # @rbs @inspect_replaced: bool
    # @rbs @raise_replaced: bool
    # @rbs @timed: bool
    # @rbs @others: Hash[String, Set[String]]

    # names gives each constant that a text writes with the constant it
    # gives it: `Moment = Time` is a Time too.
    # @rbs texts: Hash[String, String] -- every text of the app
    # @rbs stand_ins: Array[String]
    # @rbs given: ^(Symbol) -> bool -- whether the app gives a method of the name to anything
    #: (Hash[String, String], Array[String], ^(Symbol) -> bool) -> void
    def initialize(texts, stand_ins, given)
      @any = ASKS.any? { given.call(_1) } || AssociationWrites.stood_in?(unmocked(texts), stand_ins - READ)
      @equal = given.call(:===)
      @inspect_replaced = given.call(:inspect)
      @raise_replaced = given.call(:raise)
      @timed = stand_ins.any? { READ.include?(_1) } || texts.each_value.any? { _1.scrub.match?(TIMED) }
      @written = Set.new
      @scoped = Set.new
      @dynamic = false
      @others = Hash.new { |all, name| all[name] = Set.new }
      texts.each_value { |text| constants(text) if text.match?(/\b(?:class|module|const_set)\b|\b[A-Z]\w*\s*(?:\|\||&&)?[=,]/) }
    end

    # Whether a text may hold such a test. One with no call in it may.
    # @rbs text: String
    #: (String) -> bool
    def may?(text) = text.scrub.match?(MAY)

    # A parenthesized sequence tests the value of its last expression.
    #: (Prism::Node?) -> Prism::Node?
    def tested_value(node)
      loop do
        group = node
        break unless group.is_a?(Prism::ParenthesesNode)

        body = group.body
        return unless body.is_a?(Prism::StatementsNode)

        node = body.body.last
      end
      node
    end

    # The checker may name Module#=== even when Ruby will run an override.
    #: (Prism::Node?) -> bool
    def other_answer?(receiver)
      receiver = tested_value(receiver)
      (receiver && shadowed?(receiver)) || among?(receiver, EQUALS, @equal)
    end

    #: (Prism::Node) -> bool
    def shadowed?(receiver) = @dynamic || @written.include?(receiver.slice.split("::").last.to_s)

    # A singleton method on the receiver can return instead of raising.
    #: () -> bool
    def raise_replaced? = @raise_replaced

    #: () -> bool
    def inspect_replaced? = @inspect_replaced

    # Whether Active Support may be loaded.
    #: () -> bool
    def timed? = @timed

    # @rbs text: String
    # @rbs calls: Array[Parameters::Call]
    #: (String, Array[Parameters::Call]) -> NextValues::Found
    def scan(text, calls)
      return NextValues::NONE unless may?(text)

      result = Trees.of(text)
      return NextValues::NONE unless result.success?

      rows = {} #: Hash[[Integer, String], Array[Parameters::Call]]
      calls.each { |call| (rows[[call.line, call.name]] ||= []) << call }
      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      queue = [[result.value, result.value, []]] #: Array[[Prism::Node, Prism::Node, Array[Prism::Node]]]
      queue.each do |node, scope, above|
        node.compact_child_nodes.each { |child| NextValues::SCOPES.any? { child.is_a?(_1) } ? queue << [child, child, []] : queue << [child, scope, [*above, node]] }
        next unless passes?(node, rows) || told_nil?(node, scope, above, rows)

        defs[scope.location.start_line] ||= "it tests a value of no known class on line #{node.location.start_line}, and an object of another class may pass the test" if scope.is_a?(Prism::DefNode)
        NextValues.carriers(scope, scope, lines)
      end
      NextValues::Found.new(defs: defs, lines: lines)
    end

    private

    # The texts without the mocks that answer for no class.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Hash[String, String]
    def unmocked(texts)
      texts.transform_values { |text| text.include?("Minitest::Mock") && !text.scrub.match?(TOLD) ? text.scrub.gsub(MOCK, "") : text }
    end

    # Notes each constant a text writes with another constant.
    #: (String) -> void
    def constants(text)
      aliases = text.match?(/\b[A-Z]\w*\s*(?:\|\|)?=\s*(?:::)?[A-Z]/)
      program = Trees.of(text).value
      top = program.statements.body.to_set
      nodes = [program] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        # A guard can name a constant inherited from a prepended module.
        # Keep possible writes separate from aliases used by the type rules.
        case node
        when Prism::ClassNode, Prism::ModuleNode
          # A nested declaration binds a constant just as an assignment
          # does. A prepended module can supply that name to a guard.
          path = node.constant_path
          if (path.is_a?(Prism::ConstantReadNode) && !top.include?(node)) || (path.is_a?(Prism::ConstantPathNode) && path.parent)
            @scoped << node.name.to_s
          end
        when Prism::CallNode
          args = node.arguments&.arguments || []
          selector = args.first
          indirect = %i[send __send__ public_send].include?(node.name) &&
                     (selector.is_a?(Prism::SymbolNode) || selector.is_a?(Prism::StringNode)) && selector.unescaped == "const_set"
          if node.name == :const_set || indirect
            key = args[indirect ? 1 : 0]
            if key.is_a?(Prism::StringNode) || key.is_a?(Prism::SymbolNode)
              @written << key.unescaped.scrub
              @scoped << key.unescaped.scrub
            else
              @dynamic = true
            end
          end
        when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
          @written << node.name.to_s
          # A simple top-level alias is already followed by among?.
          @scoped << node.name.to_s unless top.include?(node)
        when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode
          @written << node.target.name.to_s
          @scoped << node.target.name.to_s
        end
        next unless aliases
        next unless node.is_a?(Prism::ConstantWriteNode) || node.is_a?(Prism::ConstantOrWriteNode) || node.is_a?(Prism::ConstantPathWriteNode)

        name = node.is_a?(Prism::ConstantPathWriteNode) ? node.target.name : node.name
        @others[name.to_s] << node.value.slice.split("::").last.to_s if constant?(node.value)
      end
    end

    #: (Prism::Node?) -> bool
    def scoped?(node)
      # Ruby resolves the first name of a relative path in the same scope.
      loop do
        path = node
        break unless path.is_a?(Prism::ConstantPathNode)

        node = tested_value(path.parent)
      end
      node.is_a?(Prism::ConstantReadNode) && (@dynamic || @scoped.include?(node.name.to_s))
    end

    # Whether the node tests a value with no type for a class that another
    # object passes for.
    # @rbs node: Prism::Node
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    #: (Prism::Node, Hash[[Integer, String], Array[Parameters::Call]]) -> bool
    def passes?(node, rows)
      case node
      when Prism::CallNode
        asked = tested_value(node.arguments&.arguments&.first)
        if ASKS.include?(node.name)
          # A bare class name can come from a mixin or a later const_set.
          # In that case the checker's class need not be Ruby's.
          return true if scoped?(asked)

          on = node.receiver
          !on.nil? && !on.is_a?(Prism::SelfNode) && ((among?(asked, PASSES, @any) && untyped?(node, rows, (asked if @any)) { _1.receiver_type }) || length?(node, asked, rows))
        elsif node.name == :===
          receiver = tested_value(node.receiver)
          return true if scoped?(receiver)

          among?(receiver, EQUALS, @equal) && untyped?(node, rows) { _1.arguments.last&.last }
        else false
        end
      when Prism::CaseNode
        node.conditions.any? do |each|
          each.conditions.any? do |condition|
            test = tested_value(condition)
            # A bare name can come from a prepended module.
            scoped?(test) || (test.is_a?(Prism::ConstantReadNode) && shadowed?(test)) || among?(test, EQUALS, @equal)
          end
        end
      when Prism::CaseMatchNode then node.conditions.any? { |each| each.is_a?(Prism::InNode) && pattern?(each.pattern) }
      when Prism::MatchPredicateNode, Prism::MatchRequiredNode then pattern?(node.pattern)
      else false
      end
    end

    # @rbs pattern: Prism::Node
    #: (Prism::Node) -> bool
    def pattern?(pattern)
      nodes = [pattern] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.compact_child_nodes)
        scoped?(node) || among?(node, EQUALS, @equal)
      end
    end

    # Whether the node is a constant that may name one of the classes, or,
    # where any counts, a constant at all.
    # @rbs node: Prism::Node?
    # @rbs classes: Set[String]
    # @rbs any: bool
    #: (Prism::Node?, Set[String], bool) -> bool
    def among?(node, classes, any)
      return false unless node && constant?(node)
      return any unless @timed && !any

      names = [node.slice.split("::").last.to_s]
      names.each { |name| names.concat(@others.fetch(name, Set.new).to_a - names) }
      names.any? { classes.include?(_1) }
    end

    # Whether the checker gave no class to what the block reads from a row
    # of the call, or has no row of it. Where asked is given, a type that
    # does not name that class does not say it either.
    # @rbs node: Prism::CallNode
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    # @rbs asked: Prism::Node?
    # @rbs &type: (Parameters::Call) -> String?
    #: (Prism::CallNode, Hash[[Integer, String], Array[Parameters::Call]], ?Prism::Node?) { (Parameters::Call) -> String? } -> bool
    def untyped?(node, rows, asked = nil, &type)
      found = rows.fetch([(node.message_loc || node.location).start_line, node.name.to_s], []) + rows.fetch([node.location.start_line, node.name.to_s], [])
      name = asked && /\b#{Regexp.escape(asked.slice.split("::").last.to_s)}\b/ #: Regexp?
      found.empty? || found.any? { |row| (held = type.call(row)).nil? || held.match?(/\buntyped\b/) || held.match?(ZONED) || (name && !held.match?(name)) }
    end

    # Whether a value that may be a Duration is asked for any class but that.
    # @rbs node: Prism::CallNode
    # @rbs asked: Prism::Node?
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    #: (Prism::CallNode, Prism::Node?, Hash[[Integer, String], Array[Parameters::Call]]) -> bool
    def length?(node, asked, rows)
      return false unless asked && constant?(asked) && asked.slice.split("::").last != "Duration"

      [node.message_loc&.start_line, node.location.start_line].any? { |line| rows.fetch([line.to_i, node.name.to_s], []).any? { _1.receiver_type.to_s.match?(LENGTH) } }
    end

    # Whether the def reads a value with no type where a `nil?` on it said
    # yes: an object of a library may say so of itself, as Mime::NullType
    # does, and the checker takes it for nil there.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node
    # @rbs above: Array[Prism::Node]
    # @rbs rows: Hash[[Integer, String], Array[Parameters::Call]]
    #: (Prism::Node, Prism::Node, Array[Prism::Node], Hash[[Integer, String], Array[Parameters::Call]]) -> bool
    def told_nil?(node, scope, above, rows)
      return false unless node.is_a?(Prism::CallNode) && node.name == :nil? && (value = node.receiver) && !value.is_a?(Prism::SelfNode)

      where_nil(node, scope, above).any? { reads?(_1, value.slice) } && untyped?(node, rows) { _1.receiver_type&.gsub(ZONED, "") }
    end

    # The parts of the scope that run only where the test said yes. `said`
    # is what the expression around the test gives there.
    # @rbs test: Prism::CallNode
    # @rbs scope: Prism::Node
    # @rbs above: Array[Prism::Node]
    #: (Prism::CallNode, Prism::Node, Array[Prism::Node]) -> Array[Prism::Node]
    def where_nil(test, scope, above)
      said = true
      within = test #: Prism::Node
      found = [] #: Array[Prism::Node]
      above.reverse_each do |node|
        case node
        when Prism::ParenthesesNode, Prism::StatementsNode, Prism::ArgumentsNode then nil
        when Prism::CallNode
          return found unless node.name == :! && !node.safe_navigation? && node.receiver.equal?(within)

          said = !said
        when Prism::AndNode, Prism::OrNode
          # The right side runs where the left one gave true, or false.
          goes_on = node.is_a?(Prism::AndNode)
          found << node.right if within.equal?(node.left) && said == goes_on
          return found unless said == goes_on
        when Prism::IfNode, Prism::UnlessNode
          return found unless within.equal?(node.predicate)

          other = node.is_a?(Prism::IfNode) ? node.subsequent : node.else_clause
          runs, skips = (node.is_a?(Prism::IfNode) == said) ? [node.statements, other] : [other, node.statements] #: [Prism::Node?, Prism::Node?]
          found << runs if runs
          # Where the other branch leaves, all after the condition is such a
          # part, and that branch is none. Which statements come after is not
          # asked.
          found.concat(beside(scope, skips)) if skips && leaves?(skips)
          return found
        when Prism::WhileNode, Prism::UntilNode
          return [*found, scope]
        else return found
        end
        within = node
      end
      found
    end

    # The largest parts of the scope that hold nothing of the node.
    # @rbs scope: Prism::Node
    # @rbs node: Prism::Node
    #: (Prism::Node, Prism::Node) -> Array[Prism::Node]
    def beside(scope, node)
      place = node.location
      scope.compact_child_nodes.flat_map do |child|
        next [] if child.equal?(node)

        at = child.location
        at.start_offset <= place.start_offset && at.end_offset >= place.end_offset ? beside(child, node) : [child]
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def leaves?(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.any? do |each|
        nodes.concat(each.compact_child_nodes)
        each.is_a?(Prism::ReturnNode) || each.is_a?(Prism::NextNode) || each.is_a?(Prism::BreakNode) || (each.is_a?(Prism::CallNode) && %i[raise fail throw exit abort].include?(each.name))
      end
    end

    # Whether a part reads the value for anything but a `nil?` of it.
    # @rbs part: Prism::Node
    # @rbs value: String
    #: (Prism::Node, String) -> bool
    def reads?(part, value)
      nodes = [part] #: Array[Prism::Node]
      nodes.any? do |node|
        nodes.concat(node.is_a?(Prism::CallNode) && node.name == :nil? ? [] : node.compact_child_nodes)
        # `{ paid: }` reads paid, and its text holds the colon.
        !SAID.include?(node.class) && (node.is_a?(Prism::ImplicitNode) ? node.slice.delete_suffix(":") : node.slice) == value
      end
    end

    #: (Prism::Node?) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
  end
end
