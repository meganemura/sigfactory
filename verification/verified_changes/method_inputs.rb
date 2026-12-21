# frozen_string_literal: true

require_relative "local_inputs"
require_relative "early_exit"
require_relative "nullable_uses"

module VerifiedChanges
  class MethodInputs < LocalInputs
    include EarlyExit
    include NullableUses
    Definition = Data.define(:key, :file, :node, :id)

    MODELS = (DirectInputs::MODELS | Constructor::MODELS) + %w[Fields Lifetime Branch LocalInput MethodInput EarlyExit]
    RULES = %i[redirect text control union fallback boolean setter ivar integer].freeze

    def initialize(rules: RULES)
      @rules = rules
      @types = {}
      super()
      @proofs = {}
      @index = Hash.new { |h, k| h[k] = [] }
    end

    def index(root)
      @inventory = []
      id = 100
      Dir.glob("{app,lib}/**/*.rb", base: root).sort.each do |path|
        tree = Prism.parse_file(File.join(root, path))
        raise "parse failure in #{path}" unless tree.success?
        GeneratedConstructors.walk(tree.value) do |node, parents|
          next unless node.is_a?(Prism::DefNode)
          @inventory << [path, node]
          next unless parents[-2].is_a?(Prism::ClassNode) || parents[-2].is_a?(Prism::ModuleNode)
          next if node.receiver && !node.receiver.is_a?(Prism::SelfNode)
          owner = GeneratedConstructors.owner(parents)
          next if !owner || owner.empty?
          key = [owner, !node.receiver.nil?, node.name]
          @index[key] << Definition.new(key, path, node, id += 1)
        end
      end
      @index.values.select(&:one?).map(&:first).select do |d|
        next true if !d.node.body && @rules.include?(:union)
        d.node.body.is_a?(Prism::StatementsNode) && !unsafe_scope?(d.node)
      end
    end

    def target(call)
      return unless call.is_a?(Prism::CallNode) && !call.safe_navigation? && !call.block
      return if call.attribute_write?
      owner, singleton, = @current.key
      case call.receiver
      when nil, Prism::SelfNode
        @proofs[[owner, singleton, call.name]]
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        @proofs[[call.receiver.slice.delete_prefix("::"), true, call.name]]
      end
    end

    def default_redirect?(node)
      return false unless @current.file.start_with?("app/controllers/") &&
        node.is_a?(Prism::CallNode) && node.name == :redirect_to && !node.safe_navigation? && !node.block &&
        (!node.receiver || node.receiver.is_a?(Prism::SelfNode))
      args = node.arguments&.arguments || []
      return false unless (1..2).cover?(args.size)
      dest, options = args
      route = dest.is_a?(Prism::CallNode) && !dest.safe_navigation? && dest.name.to_s.end_with?("_path", "_url")
      return false unless route || dest.is_a?(Prism::StringNode) || dest.is_a?(Prism::InterpolatedStringNode)
      return true unless options
      return false unless options.is_a?(Prism::KeywordHashNode) || options.is_a?(Prism::HashNode)
      options.elements.all? do |pair|
        pair.is_a?(Prism::AssocNode) && pair.key.is_a?(Prism::SymbolNode) && pair.key.unescaped != "status"
      end
    end

    # Bit positions correspond to Kind.strings, integers, nullable and booleans.
    TYPES = [nil, "String", "Integer", "String | Integer", "nil", "String?",
             "Integer?", "(String | Integer)?", "bool", "String | bool", "Integer | bool",
             "String | Integer | bool", "bool?", "(String | bool)?", "(Integer | bool)?",
             "(String | Integer | bool)?"].freeze

    def sources_type(sources)
      mask = sources.reduce(0) { |bits, (_, id, mask)| bits | (mask || TYPES.index(@types.fetch(id))) }
      TYPES.fetch(mask)
    end

    def result_type(fact)
      sources_type(fact.sources)
    end

    def kind(type)
      bits = TYPES.index(type)
      "⟨#{bits[0] == 1}, #{bits[1] == 1}, #{bits[2] == 1}, #{bits[3] == 1}⟩"
    end

    def as_type(fact, type)
      return fact.term if result_type(fact) == type
      "(widen #{kind(type)} #{fact.term} (by decide))"
    end

    def nil_fact(line)
      Fact.new("nilResult", true, [[line, 9]])
    end

    # Missing syntax in a value-producing branch yields nil. An unknown
    # expression or absent local binding still uses ENTRY.
    def visit(node, env, prior = ENTRY)
      return nil_fact(@current.node.location.start_line) if !node && @rules.include?(:union)
      if @rules.include?(:ivar) && node.is_a?(Prism::InstanceVariableWriteNode)
        return assignment_result(visit(node.value, env))
      end
      if @rules.include?(:setter) && node.is_a?(Prism::CallNode) && node.attribute_write? &&
         !node.safe_navigation? && !node.block && writes(node).empty?
        # Only Ruby assignment syntax discards the setter's return. In
        # particular, obj.[]=(key, value) is an ordinary method call.
        rhs = node.arguments&.arguments&.last
        if rhs
          inspect_call(node, env)
          inspect_calls(node.receiver, env)
          node.arguments.arguments[0...-1].each { inspect_calls(_1, env) }
          return assignment_result(visit(rhs, env.dup))
        end
      end
      if @rules.include?(:fallback) && node.is_a?(Prism::OrNode) && writes(node).empty?
        left = visit(node.left, env.dup)
        right = visit(node.right, env.dup)
        return ENTRY unless left.known && right.known
        term = "(fallbackResult #{left.term} #{right.term})"
        return ENTRY if term.size > LIMIT
        # Retain provenance even when nil is eliminated from the left.
        kept = left.sources.map { |line, id, mask| [line, id, (mask || TYPES.index(@types.fetch(id))) & ~4] }
        return Fact.new(term, true, kept | right.sources)
      end
      super
    end

    def assignment_result(rhs)
      return ENTRY unless rhs.known
      term = "(assignmentResult #{rhs.term})"
      term.size > LIMIT ? ENTRY : Fact.new(term, true, rhs.sources)
    end

    def producer_fact(node, _prior)
      return nil_fact(node.location.start_line) if @rules.include?(:union) && node.is_a?(Prism::NilNode)
      if @rules.include?(:integer) && node.is_a?(Prism::IntegerNode)
        return Fact.new("(integerResult (#{node.value}))", true, [[node.location.start_line, 11]])
      end
      if @rules.include?(:boolean) && (node.is_a?(Prism::TrueNode) || node.is_a?(Prism::FalseNode))
        return Fact.new("(boolResult #{node.is_a?(Prism::TrueNode)})", true, [[node.location.start_line, 10]])
      end
      if (d = target(node))
        Fact.new("(reuse #{d.id} proof#{d.id})", true, [[node.location.start_line, d.id]])
      elsif @rules.include?(:redirect) && default_redirect?(node)
        Fact.new("(redirect false false (by decide))", true, [[node.location.start_line, 7]])
      elsif @rules.include?(:text) && (node.is_a?(Prism::StringNode) || node.is_a?(Prism::InterpolatedStringNode))
        n = node.is_a?(Prism::StringNode) ? 1 : node.parts.length
        Fact.new("(text #{n})", true, [[node.location.start_line, 8]])
      elsif (c = DirectInputs.producer(node))
        Fact.new("(leaf (.store .entry #{c.first}) (by decide))", true, [[node.location.start_line, c.first]])
      else
        ENTRY
      end
    end

    def merge(a, b)
      return ENTRY unless a.known && b.known
      return ENTRY unless @rules.include?(:union) || result_type(a) == result_type(b)
      return a if a == b
      type = @rules.include?(:union) ? sources_type(a.sources | b.sources) : result_type(a)
      term = "(both #{as_type(a, type)} #{as_type(b, type)})"
      term.size > LIMIT ? ENTRY : Fact.new(term, true, a.sources | b.sources)
    end

    def argument_fact(arg, env)
      return producer_fact(arg, ENTRY) if target(arg)
      super
    end

    def analyze(d)
      @current = d
      @method = d.node.name
      @rows = []
      body = d.node.body
      return nil_fact(d.node.location.start_line) unless body
      tail = body.body.last
      explicit = tail.is_a?(Prism::ReturnNode) && tail.arguments&.arguments&.one?
      bad_exit = body.breadth_first_search do |n|
        n.is_a?(Prism::BreakNode) || (n.is_a?(Prism::ReturnNode) && !(explicit && n.equal?(tail)))
      end
      if @rules.include?(:control) && (bad_exit || tail.is_a?(Prism::CaseNode))
        return early_result(body)
      end
      env = {}
      fact = ENTRY
      body.body.each do |stmt|
        expr = explicit && stmt.equal?(tail) ? tail.arguments.arguments.first : stmt
        fact = visit(expr, env)
      end
      bad_exit ? ENTRY : fact
    end

    def report(root)
      @types = { 2 => "String", 4 => "String", 6 => "String", 7 => "Integer", 8 => "String", 9 => "nil", 10 => "bool", 11 => "Integer" }
      @proofs.clear
      @index.clear
      defs = index(root)
      code = +"import EarlyExit\nopen MethodInput\n"
      summaries = []
      loop do
        count = @proofs.size
        defs.each do |d|
          next if @proofs.key?(d.key)
          fact = analyze(d)
          next unless fact.known
          code << "def proof#{d.id} := checkedAs #{kind(result_type(fact))} #{fact.term}\n#print axioms proof#{d.id}\n"
          @types[d.id] = result_type(fact)
          summaries << { key: d.key, id: d.id, file: d.file, line: d.node.location.start_line,
                         sources: fact.sources, type: @types[d.id] }
          @proofs[d.key] = d
        end
        break if count == @proofs.size
      end
      sites = []
      defs.each do |d|
        analyze(d)
        @rows.each do |row|
          next unless row[:sources].any? { |_, id| id >= 100 }
          args = row[:offsets].map.with_index { |off, j| off == row[:offset] ? ".result" : ".other #{j}" }
          type = sources_type(row[:sources])
          code << "def site#{sites.size} := deliver (checkedAs #{kind(type)} #{row[:flow]}) [#{args.join(', ')}] #{row[:position]} (by decide)\n"
          sites << row.merge(type: type, file: d.file, caller: d.key)
        end
      end
      uses = nullable_uses(defs, code)
      extra = block_given? ? yield(code, defs) : []
      Constructor.verify(code, models: MODELS + extra)
      { requires: "normal returns, core contracts, indexed dispatch, String route helpers and reviewed Rails redirect behavior",
        methods: summaries.size, reused_returns: summaries.count { |s| s[:sources].any? { |_, id| id >= 100 } },
        arguments: sites.size, nullable_uses: uses, summaries: summaries, sites: sites }
    end

    def self.compare(root)
      previous = LocalInputs.report(root)
      result = new.report(root)
      # DirectInputs uses selector offsets. Match on the actual argument
      # start so the same position cannot be counted in both reports.
      direct = Dir.glob("{app,lib}/**/*.rb", base: root).flat_map do |path|
        DirectInputs.scan(File.join(root, path)).map { [path, _1[:result_offset]] }
      end
      old = direct + previous[:sites].map { [_1[:file], _1[:offset]] }
      fresh = result[:sites].map { [_1[:file], _1[:offset]] }.uniq - old
      result.merge(files: previous[:files], previous: old.uniq.size, added: fresh.size,
                   conditional: (old | fresh).size)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby method_inputs.rb APP" unless ARGV.one?
  puts JSON.pretty_generate(VerifiedChanges::MethodInputs.compare(ARGV.first))
end
