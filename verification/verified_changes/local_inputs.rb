# frozen_string_literal: true

require_relative "direct_inputs"

module VerifiedChanges
  class LocalInputs
    Fact = Data.define(:term, :known, :sources)
    ENTRY = Fact.new(".entry", false, [])
    LIMIT = 4096

    def initialize
      @rows = []
    end

    def store(prior, id, line)
      term = "(.store #{prior.term} #{id})"
      return ENTRY if term.size > LIMIT
      Fact.new(term, id != 0, id.zero? ? [] : [[line, id]])
    end

    def merge(a, b)
      return a if a == b
      term = "(.branch #{a.term} #{b.term})"
      return ENTRY if term.size > LIMIT
      Fact.new(term, a.known && b.known, (a.sources | b.sources))
    end

    def scan(file)
      tree = Prism.parse_file(file)
      raise "parse failure in #{file}" unless tree.success?
      GeneratedConstructors.walk(tree.value) do |node, _|
        next unless node.is_a?(Prism::DefNode) && node.body.is_a?(Prism::StatementsNode)
        @method = node.name
        next if unsafe_scope?(node)
        visit(node.body, {})
      end
      @rows
    end

    def unsafe_scope?(node)
      # A captured writer can run later, even in another statement.
      node.body.breadth_first_search do |n|
        (n.is_a?(Prism::CallNode) && %i[binding eval local_variable_set].include?(n.name)) ||
          ((n.is_a?(Prism::BlockNode) || n.is_a?(Prism::LambdaNode)) && !writes(n).empty?)
      end
    end

    def writes(node)
      names = []
      GeneratedConstructors.walk(node) do |n, _|
        names << n.name if n.type.to_s.match?(/\Alocal_variable_.*(write|target)_node\z/)
      end
      names
    end

    def branch(node, env, prior)
      visit(node.predicate, env)
      left, right = env.dup, env.dup
      a = visit(node.statements, left, prior)
      other = node.is_a?(Prism::UnlessNode) ? node.else_clause : node.subsequent
      b = visit(other, right, prior)
      (left.keys | right.keys).each do |key|
        env[key] = merge(left.fetch(key, ENTRY), right.fetch(key, ENTRY))
      end
      merge(a, b)
    end

    def visit(node, env, prior = ENTRY)
      case node
      when Prism::StatementsNode
        result = ENTRY
        node.body.each { |child| result = visit(child, env, prior) }
        result
      when Prism::ElseNode
        visit(node.statements, env, prior)
      when Prism::IfNode, Prism::UnlessNode
        branch(node, env, prior)
      when Prism::LocalVariableWriteNode
        env[node.name] = visit(node.value, env, env.fetch(node.name, ENTRY))
      when Prism::LocalVariableReadNode
        env.fetch(node.name, ENTRY)
      when nil
        ENTRY
      else
        # Unsupported effects kill every possibly written binding before
        # inspecting the expression, including earlier argument writes.
        writes(node).each { |key| env[key] = ENTRY }
        inspect_calls(node, env)
        producer_fact(node, prior)
      end
    end

    def producer_fact(node, prior)
      contract = DirectInputs.producer(node)
      store(prior, contract ? contract.first : 0, node.location.start_line)
    end

    def argument_fact(arg, env)
      return ENTRY unless arg.is_a?(Prism::LocalVariableReadNode) && arg.depth.zero?
      env.fetch(arg.name, ENTRY)
    end

    def inspect_calls(node, env)
      return unless node.is_a?(Prism::CallNode) || node.is_a?(Prism::ArgumentsNode) ||
                    node.is_a?(Prism::ReturnNode) || node.is_a?(Prism::InstanceVariableWriteNode) ||
                    node.is_a?(Prism::ClassVariableWriteNode) || node.is_a?(Prism::GlobalVariableWriteNode)
      inspect_call(node, env)
      node.compact_child_nodes.each { inspect_calls(_1, env) }
    end

    def inspect_call(node, env)
      if node.is_a?(Prism::CallNode) && node.arguments && !node.safe_navigation?
        args = node.arguments.arguments
        unless args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::KeywordHashNode) ||
                           _1.is_a?(Prism::ForwardingArgumentsNode) }
          args.each_with_index do |arg, i|
            fact = argument_fact(arg, env)
            next unless fact.known
            @rows << { caller: @method, callee: node.name, local: (arg.name if arg.is_a?(Prism::LocalVariableReadNode)),
                       line: arg.location.start_line,
                       position: i, offsets: args.map { _1.location.start_offset }, offset: arg.location.start_offset,
                       flow: fact.term, sources: fact.sources, type: "String" }
          end
        end
      end
    end

    def self.verify(rows)
      code = +"import LocalInput\nopen LocalInput\n"
      rows.each_with_index do |row, i|
        args = row[:offsets].map.with_index { |off, j| off == row[:offset] ? ".result" : ".other #{j}" }
        code << "def local#{i} := argument #{row[:flow]} [#{args.join(', ')}] #{row[:position]} (by decide) (by decide)\n"
        code << "#print axioms local#{i}\n"
      end
      Constructor.verify(code, models: DirectInputs::MODELS + ["LocalInput"])
    end

    def self.report(root)
      direct = DirectInputs.report(root)
      rows = Dir.glob("{app,lib}/**/*.rb", base: root).sort.flat_map do |path|
        new.scan(File.join(root, path)).map { _1.merge(file: path) }
      end
      verify(rows)
      { files: direct[:files], direct: direct[:conditional], local: rows.size,
        conditional: direct[:conditional] + rows.size, requires: direct[:requires], sites: rows }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby local_inputs.rb APP" unless ARGV.one?
  puts JSON.pretty_generate(VerifiedChanges::LocalInputs.report(ARGV.first))
end
