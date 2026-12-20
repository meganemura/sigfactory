# frozen_string_literal: true

require_relative "local_inputs"

module VerifiedChanges
  class MethodInputs < LocalInputs
    Definition = Data.define(:key, :file, :node, :id)

    def initialize
      super
      @proofs = {}
      @index = Hash.new { |h, k| h[k] = [] }
    end

    def index(root)
      id = 100
      Dir.glob("{app,lib}/**/*.rb", base: root).sort.each do |path|
        tree = Prism.parse_file(File.join(root, path))
        raise "parse failure in #{path}" unless tree.success?
        GeneratedConstructors.walk(tree.value) do |node, parents|
          next unless node.is_a?(Prism::DefNode)
          next unless parents[-2].is_a?(Prism::ClassNode) || parents[-2].is_a?(Prism::ModuleNode)
          next if node.receiver && !node.receiver.is_a?(Prism::SelfNode)
          owner = GeneratedConstructors.owner(parents)
          next if !owner || owner.empty?
          key = [owner, !node.receiver.nil?, node.name]
          @index[key] << Definition.new(key, path, node, id += 1)
        end
      end
      @index.values.select(&:one?).map(&:first).select do |d|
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

    def producer_fact(node, _prior)
      if (d = target(node))
        Fact.new("(reuse #{d.id} proof#{d.id})", true, [[node.location.start_line, d.id]])
      elsif (c = DirectInputs.producer(node))
        Fact.new("(leaf (.store .entry #{c.first}) (by decide))", true, [[node.location.start_line, c.first]])
      else
        ENTRY
      end
    end

    def merge(a, b)
      return ENTRY unless a.known && b.known
      return a if a == b
      term = "(both #{a.term} #{b.term})"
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
      tail = body.body.last
      explicit = tail.is_a?(Prism::ReturnNode) && tail.arguments&.arguments&.one?
      bad_exit = body.breadth_first_search do |n|
        n.is_a?(Prism::BreakNode) || (n.is_a?(Prism::ReturnNode) && !(explicit && n.equal?(tail)))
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
      @proofs.clear
      @index.clear
      defs = index(root)
      code = +"import MethodInput\nopen MethodInput\n"
      summaries = []
      loop do
        count = @proofs.size
        defs.each do |d|
          next if @proofs.key?(d.key)
          fact = analyze(d)
          next unless fact.known
          code << "def proof#{d.id} := #{fact.term}\n#print axioms proof#{d.id}\n"
          summaries << { key: d.key, id: d.id, file: d.file, line: d.node.location.start_line,
                         sources: fact.sources, type: "String" }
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
          code << "def site#{sites.size} := deliver #{row[:flow]} [#{args.join(', ')}] #{row[:position]} (by decide)\n"
          sites << row.merge(file: d.file, caller: d.key)
        end
      end
      Constructor.verify(code, models: DirectInputs::MODELS + %w[LocalInput MethodInput])
      { requires: "normal returns, core contracts and dispatch to the indexed bodies",
        methods: summaries.size, reused_returns: summaries.count { |s| s[:sources].any? { |_, id| id >= 100 } },
        arguments: sites.size, summaries: summaries, sites: sites }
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
