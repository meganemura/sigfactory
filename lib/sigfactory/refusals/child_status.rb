# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"

module Sigfactory
  # The reads of `$?` behind a line that ran a process:
  #
  #     out = `git status 2>&1`
  #     raise out unless $?.success?
  #
  # `$?` is nil until the thread has waited for a process, and holds a status
  # ever after. The checker knows no line that sets it. `edits` writes
  # `($?||::Kernel.raise)` in place of each read that such a line comes before
  # on every way through the def, and the checker says what is left of its
  # refusals (LiteralShapes). `Process.last_status` is the same value.
  #
  # A method of the same text that runs a process on every way through it, as
  # `def sh(command) = system(command)`, is such a line where it is called.
  # Any other call may have run none.
  #
  # Ruby puts nil back into `$?` where it closes a pipe of `popen` whose
  # process something else waited for. So in a def that opens one and waits
  # by itself, no status is known behind a `close` or the end of the block.
  #
  # It is pure: a tree in, the places of its text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  class ChildStatus
    CALLED = /\$\?|\blast_status\b/ #: Regexp

    # What runs a process to its end, or raises.
    RUNS = %i[system `].freeze #: Array[Symbol]
    WAITS = %i[wait wait2 waitpid waitpid2].freeze #: Array[Symbol]

    # What nothing comes after.
    LEAVES = %i[raise fail abort exit exit!].freeze #: Array[Symbol]

    # The methods that run their block once before they come back, or raise.
    ONCE = %i[tap then yield_self chdir transaction synchronize silence].freeze #: Array[Symbol]

    # A block of these may run in another thread, whose `$?` is its own.
    THREADS = /\A(?:::)?(?:Thread|Ractor|Parallel|Async|Concurrent)\b/ #: Regexp
    LATER = %i[async defer post schedule spawn submit].freeze #: Array[Symbol]

    # What runs its parts one after the other.
    IN_TURN = [
      Prism::StatementsNode, Prism::ArgumentsNode, Prism::ParenthesesNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::SplatNode, Prism::AssocSplatNode,
      Prism::ElseNode, Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode, Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::MultiWriteNode, Prism::ProgramNode
    ].freeze #: Array[singleton(Prism::Node)]

    # What may close a pipe: a call by that name, and `popen` with a block.
    CLOSES = /\bclose(?:_read)?\b|\bpopen\b.*(?:\{|\bdo\b|&)/m #: Regexp

    # @rbs @program: Prism::Node
    # @rbs @found: Array[FilteredLists::place]
    # @rbs @defs: Hash[Symbol, Array[Prism::DefNode]]
    # @rbs @running: Hash[Symbol, bool]
    # @rbs @drops: bool

    # Each place is as FilteredLists gives it.
    # @rbs program: Prism::Node
    #: (Prism::Node) -> Array[FilteredLists::place]
    def self.edits(program) = new(program).edits

    # @rbs program: Prism::Node
    #: (Prism::Node) -> void
    def initialize(program)
      @program = program
      @found = []
      @defs = {}
      @running = {}
      @drops = drops?(program)
      waiting = [program] #: Array[Prism::Node]
      while (node = waiting.shift)
        waiting.concat(node.compact_child_nodes)
        (@defs[node.name] ||= []) << node if node.is_a?(Prism::DefNode)
      end
    end

    #: () -> Array[FilteredLists::place]
    def edits
      step(@program, false)
      @found.uniq
    end

    private

    # Whether a process has run once Ruby is through with the node, where ran
    # says so of the time before it. What is behind a `return` is never read,
    # so a way that leaves counts as one that ran a process.
    # @rbs node: Prism::Node?
    # @rbs ran: bool
    #: (Prism::Node?, bool) -> bool
    def step(node, ran) = passed(node, ran) && !(@drops && !IN_TURN.include?(node.class) && CLOSES.match?(node&.slice.to_s))

    # The same, but for what a pipe that is closed on the way leaves behind.
    # @rbs node: Prism::Node?
    # @rbs ran: bool
    #: (Prism::Node?, bool) -> bool
    def passed(node, ran)
      return in_turn(node.compact_child_nodes, ran) if node && IN_TURN.include?(node.class)

      case node
      when nil, Prism::DefinedNode, Prism::EmbeddedVariableNode then ran
      when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
        within(node) { in_turn(node.compact_child_nodes, false) }
        ran
      when Prism::GlobalVariableReadNode
        read(node) if ran && node.name == :$?
        ran
      when Prism::XStringNode, Prism::InterpolatedXStringNode
        given = node.is_a?(Prism::InterpolatedXStringNode) ? in_turn(node.parts, ran) : ran
        given || !@defs.key?(:`)
      when Prism::ReturnNode, Prism::BreakNode, Prism::NextNode
        step(node.arguments, ran)
        true
      when Prism::RedoNode, Prism::RetryNode then true
      when Prism::CallNode then call(node, ran)
      when Prism::BeginNode then guarded(node, ran)
      when Prism::RescueModifierNode then [step(node.expression, ran), step(node.rescue_expression, ran)].all?
      when Prism::IfNode
        ran = step(node.predicate, ran)
        [step(node.statements, ran), step(node.subsequent, ran)].all?
      when Prism::UnlessNode
        ran = step(node.predicate, ran)
        [step(node.statements, ran), step(node.else_clause, ran)].all?
      when Prism::AndNode, Prism::OrNode
        left = step(node.left, ran)
        [left, step(node.right, left)].all?
      when Prism::CaseNode, Prism::CaseMatchNode then cases(node, ran)
      when Prism::WhileNode, Prism::UntilNode
        # `begin ... end while` runs its body ahead of the test.
        first = step(node.predicate, ran)
        step(node.statements, node.begin_modifier? ? ran : first)
        first
      when Prism::ForNode
        ran = step(node.collection, ran)
        step(node.statements, ran)
        ran
      when Prism::LambdaNode
        step(node.body, ran)
        ran
      else
        # A part of any other node may be left out, as that of `||=` is.
        node.compact_child_nodes.each { step(_1, ran) }
        ran
      end
    end

    # @rbs nodes: Array[Prism::Node]
    # @rbs ran: bool
    #: (Array[Prism::Node], bool) -> bool
    def in_turn(nodes, ran) = nodes.inject(ran) { |state, node| step(node, state) }

    # @rbs node: Prism::CallNode
    # @rbs ran: bool
    #: (Prism::CallNode, bool) -> bool
    def call(node, ran)
      asked = step(node.receiver, ran)
      # `order&.pack(system("ls"))` may run no argument.
      given = step(node.arguments, asked)
      read(node) if asked && node.name == :last_status && process?(node.receiver) && node.arguments.nil?
      block = node.block
      # With a block, `IO.popen(args, &:read)` waits for the process.
      waited = (block.is_a?(Prism::BlockNode) || (block.is_a?(Prism::BlockArgumentNode) && block.expression.is_a?(Prism::SymbolNode))) && node.name == :popen && node.receiver&.slice == "IO"
      return node.safe_navigation? ? asked : given || waited || runs?(node) unless block.is_a?(Prism::BlockNode)

      inside = step(block.body, given && !(THREADS.match?(node.receiver&.slice.to_s) || LATER.include?(node.name)))
      return asked if node.safe_navigation?

      given || waited || runs?(node) || (once?(node) && inside && !skips?(block.body))
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) { () -> bool } -> bool
    def within(node)
      outer = @drops
      @drops = drops?(node)
      answer = yield
      @drops = outer
      answer
    end

    # Whether the code both opens a pipe and waits for a process by itself.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def drops?(node) = node.slice.match?(/\bpopen\b/) && node.slice.match?(/\b(?:wait|wait2|waitpid|waitpid2|waitall|detach)\b/)

    # Whether the call runs its block once in this thread, or raises.
    # `Timeout.timeout` raises where the time runs out.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def once?(node) = ONCE.include?(node.name) || (node.name == :timeout && %w[Timeout ::Timeout].include?(node.receiver&.slice))

    # Whether the call itself leaves a status behind, or never comes back.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def runs?(node)
      # `Process.wait(pid, Process::WNOHANG)` may come back with no process.
      return WAITS.include?(node.name) && (node.arguments&.arguments || []).size <= 1 if process?(node.receiver)
      return false unless node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)

      own = @defs.fetch(node.name, [])
      return RUNS.include?(node.name) || LEAVES.include?(node.name) if own.empty?
      return false unless own.one?

      @running.fetch(node.name) do
        @running[node.name] = false
        found = @found
        @found = []
        body = own.fetch(0).body
        # A `return` in front of the process is a way past it.
        @running[node.name] = !skips?(body) && within(own.fetch(0)) { step(body, false) }
        @found = found
        @running.fetch(node.name)
      end
    end

    # Whether the code holds a way out of the def or block it stands in.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def skips?(node)
      case node
      when nil, Prism::DefNode then false
      when Prism::ReturnNode, Prism::NextNode, Prism::BreakNode then true
      else node.compact_child_nodes.any? { skips?(_1) }
      end
    end

    # @rbs node: Prism::BeginNode
    # @rbs ran: bool
    #: (Prism::BeginNode, bool) -> bool
    def guarded(node, ran)
      done = step(node.else_clause, step(node.statements, ran))
      clauses = [node.rescue_clause].compact #: Array[Prism::RescueNode]
      clauses.each do |clause|
        clause.exceptions.each { step(_1, ran) }
        done &= step(clause.statements, ran)
        following = clause.subsequent
        clauses << following if following
      end
      # The ensure runs behind each of them, and also where nothing rescued.
      step(node.ensure_clause&.statements, ran) || done
    end

    # @rbs node: Prism::CaseNode | Prism::CaseMatchNode
    # @rbs ran: bool
    #: (Prism::CaseNode | Prism::CaseMatchNode, bool) -> bool
    def cases(node, ran)
      ran = step(node.predicate, ran)
      ends = node.conditions.map do |clause|
        case clause
        when Prism::WhenNode
          clause.conditions.each { step(_1, ran) }
          step(clause.statements, ran)
        when Prism::InNode
          step(clause.pattern, ran)
          step(clause.statements, ran)
        end
      end
      # `case ... in` raises where nothing matches.
      last = node.else_clause ? step(node.else_clause, ran) : ran || node.is_a?(Prism::CaseMatchNode)
      [*ends, last].all?
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def process?(node) = %w[Process ::Process].include?(node&.slice)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def read(node) = @found.push(FilteredLists.front(node.location, "("), FilteredLists.behind(node.location, "||::Kernel.raise)"))
  end
end
