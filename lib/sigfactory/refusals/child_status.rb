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
  # process something waited for before. So the walk keeps the pipes whose
  # pid was waited for (@waited), and no status is known behind the `close`
  # of one of them, or behind the end of its block.
  #
  # It is pure: a tree in, the places of its text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  class ChildStatus
    CALLED = /\$\?|\blast_status\b/ #: Regexp

    # What runs a process to its end, or raises.
    RUNS = %i[system `].freeze #: Array[Symbol]
    WAITS = %i[wait wait2 waitpid waitpid2].freeze #: Array[Symbol]
    CLOSES = %i[close close_read].freeze #: Array[Symbol]

    # What nothing comes after.
    LEAVES = %i[raise fail abort exit exit!].freeze #: Array[Symbol]

    # The methods that run their block once before they come back, or raise.
    ONCE = %i[tap then yield_self chdir transaction synchronize silence].freeze #: Array[Symbol]

    # What has one way through it.
    PLAIN = [Prism::StatementsNode, Prism::ParenthesesNode, Prism::LocalVariableWriteNode, Prism::ProgramNode].freeze #: Array[singleton(Prism::Node)]

    # A block of these may run in another thread, whose `$?` is its own.
    THREADS = /\A(?:::)?(?:Thread|Ractor|Parallel|Async|Concurrent)\b/ #: Regexp
    LATER = %i[async defer post schedule spawn submit].freeze #: Array[Symbol]

    # @rbs @program: Prism::Node
    # @rbs @found: Array[FilteredLists::place]
    # @rbs @defs: Hash[Symbol, Array[Prism::DefNode]]
    # @rbs @running: Hash[Symbol, bool]
    # @rbs @waited: Set[String] -- the pipes, as the code spells them
    # @rbs @pids: Hash[String, String] -- the pipe behind each local that holds a pid
    # @rbs @closed: Integer -- how many such pipes the walk saw closed
    # @rbs @depth: Integer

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
      @waited = Set.new
      @pids = {}
      @closed = 0
      @depth = 0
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
    def step(node, ran)
      return passed(node, ran) if PLAIN.include?(node.class)

      @depth += 1
      answer = passed(node, ran)
      @depth -= 1
      answer
    end

    # The same, where @depth says how much stands around the node.
    # @rbs node: Prism::Node?
    # @rbs ran: bool
    #: (Prism::Node?, bool) -> bool
    def passed(node, ran)
      case node
      when nil, Prism::DefinedNode, Prism::EmbeddedVariableNode then ran
      when Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
        apart { in_turn(node.compact_child_nodes, false) }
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
        closed = @closed
        first = step(node.predicate, ran)
        step(node.statements, node.begin_modifier? ? ran : first)
        first && closed == @closed
      when Prism::ForNode
        ran = step(node.collection, ran)
        closed = @closed
        step(node.statements, ran)
        ran && closed == @closed
      when Prism::LambdaNode
        step(node.body, ran)
        ran
      when Prism::LocalVariableWriteNode
        ran = step(node.value, ran)
        named(node)
        ran
      when Prism::StatementsNode
        waited = @waited.dup
        ran = in_turn(node.body, ran)
        # What waited on a way that leaves the def is not behind it.
        @waited = waited if leaves?(node.body.last)
        ran
      when Prism::ArgumentsNode, Prism::ParenthesesNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode, Prism::SplatNode, Prism::AssocSplatNode,
           Prism::ElseNode, Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode, Prism::InstanceVariableWriteNode, Prism::MultiWriteNode, Prism::ProgramNode
        in_turn(node.compact_child_nodes, ran)
      else
        # A part of any other node may be left out, as that of `||=` is.
        closed = @closed
        node.compact_child_nodes.each { step(_1, ran) }
        ran && closed == @closed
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
      return false if closes?(node)

      waited = (block.is_a?(Prism::BlockNode) || (block.is_a?(Prism::BlockArgumentNode) && block.expression.is_a?(Prism::SymbolNode))) && node.name == :popen && node.receiver&.slice == "IO"
      return node.safe_navigation? ? asked : given || waited || runs?(node) unless block.is_a?(Prism::BlockNode)

      closed = @closed
      # The block's own pipe may have the name of one outside, and may lose
      # the name to another.
      opened = opened(block) if waited
      names = opened ? Set[opened, "#{opened} before"] : Set.new #: Set[String]
      outside = @waited & names
      @waited -= names
      inside = step(block.body, given && !(THREADS.match?(node.receiver&.slice.to_s) || LATER.include?(node.name)))
      shut = @waited.intersect?(names)
      @waited = @waited - names | outside
      if shut
        @closed += 1
        return false
      end
      return asked && closed == @closed if node.safe_navigation?

      (given && closed == @closed) || waited || runs?(node) || (once?(node) && inside && !skips?(block.body))
    end

    # A walk through code that is no part of what stands around it.
    #: () { () -> bool } -> bool
    def apart
      kept = [@waited, @pids, @closed, @depth] #: [Set[String], Hash[String, String], Integer, Integer]
      @waited, @pids, @closed, @depth = Set.new, {}, 0, 0
      answer = yield
      @waited, @pids, @closed, @depth = kept
      answer
    end

    # The parameter that a block has for the pipe.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> String?
    def opened(block)
      list = block.parameters
      return ("it" if list.is_a?(Prism::ItParametersNode)) || ("_1" if list.is_a?(Prism::NumberedParametersNode)) unless list.is_a?(Prism::BlockParametersNode)

      one = list.parameters&.requireds&.first
      one.name.to_s if one.is_a?(Prism::RequiredParameterNode)
    end

    # Keeps which pipe the pid in a local is of. A local that gets another
    # value is another pipe.
    # @rbs node: Prism::LocalVariableWriteNode
    #: (Prism::LocalVariableWriteNode) -> void
    def named(node)
      name = node.name.to_s
      @waited << "#{name} before" if @waited.include?(name)
      # A pipe that one of several ways replaces is still there on another.
      @waited.delete(name) if @depth.zero?
      pipe = piped(node.value)
      pipe ? @pids[name] = pipe : @pids.delete(name)
    end

    # The pipe whose pid the node reads.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def piped(node)
      return @pids[node.name.to_s] if node.is_a?(Prism::LocalVariableReadNode)

      node.receiver&.slice if node.is_a?(Prism::CallNode) && node.name == :pid
    end

    # Whether the call closes a pipe whose process something waited for, by
    # itself or as a method of the same text that takes the pipe. Keeps the
    # pipe that it waits for.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def closes?(node)
      own = @defs.fetch(node.name, []) if node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)
      if own&.one?
        waits, closes = touched(own.fetch(0), node.arguments&.arguments || [])
      else
        pid = piped(node.arguments&.arguments&.first) if process?(node.receiver) && [*WAITS, :detach].include?(node.name)
        waits = [pid].compact
        closes = CLOSES.include?(node.name) ? [node.receiver&.slice].compact : [] #: Array[String]
      end
      shut = closes.any? { @waited.include?(_1) || waits.include?(_1) }
      @waited.merge(waits)
      @closed += 1 if shut
      shut
    end

    # The pipes that a method waits for and the ones it closes, as its caller
    # spells them: a parameter by the argument, an instance variable alike.
    # @rbs node: Prism::DefNode
    # @rbs given: Array[Prism::Node]
    #: (Prism::DefNode, Array[Prism::Node]) -> [Array[String], Array[String]]
    def touched(node, given)
      names = (node.parameters&.requireds || []).zip(given).filter_map { |one, value| [one.name.to_s, value.slice] if one.is_a?(Prism::RequiredParameterNode) && value }.to_h #: Hash[String, String]
      waits = [] #: Array[String]
      closes = [] #: Array[String]
      waiting = [node.body].compact #: Array[Prism::Node]
      while (one = waiting.shift)
        waiting.concat(one.compact_child_nodes)
        next unless one.is_a?(Prism::CallNode)

        first = one.arguments&.arguments&.first
        waits << first.receiver&.slice.to_s if process?(one.receiver) && [*WAITS, :detach].include?(one.name) && first.is_a?(Prism::CallNode) && first.name == :pid
        closes << one.receiver&.slice.to_s if CLOSES.include?(one.name)
      end
      caller = ->(name) { names[name] || (name if name.start_with?("@")) } #: ^(String) -> String?
      [waits.filter_map(&caller), closes.filter_map(&caller)]
    end

    # Whether nothing in the def runs behind the statement.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def leaves?(node) = node.is_a?(Prism::ReturnNode) || (node.is_a?(Prism::CallNode) && node.receiver.nil? && LEAVES.include?(node.name))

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
        @running[node.name] = !skips?(body) && apart { step(body, false) }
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
      closed = @closed
      done = step(node.else_clause, step(node.statements, ran))
      ran &&= closed == @closed
      clauses = [node.rescue_clause].compact #: Array[Prism::RescueNode]
      clauses.each do |clause|
        clause.exceptions.each { step(_1, ran) }
        done &= step(clause.statements, ran)
        following = clause.subsequent
        clauses << following if following
      end
      # The ensure runs behind each of them, and also where nothing rescued.
      return done unless (ensured = node.ensure_clause)

      ran &&= closed == @closed
      closed = @closed
      last = step(ensured.statements, ran)
      last || (done && closed == @closed)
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
