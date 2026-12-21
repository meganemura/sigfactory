# frozen_string_literal: true

require_relative "method_inputs"

module VerifiedChanges
  class NilGuards < MethodInputs
    def check(root)
      @guards = []
      result = report(root) do |code, defs|
        code.prepend("import NilGuard\n")
        # A call-site witness only needs the exact block. Its enclosing
        # method need not itself have a supported return summary.
        @split = split_sources(@index.values.select(&:one?).map(&:first))
        eligible = defs.to_h { [_1.node, _1] }
        @inventory.each do |path, method|
          next unless method.body
          @current = eligible[method]
          GeneratedConstructors.walk(method.body) do |node, parents|
            next unless node.is_a?(Prism::CallNode) && node.name == :nil? &&
                        node.receiver.is_a?(Prism::LocalVariableReadNode)
            next if parents.any? { _1.is_a?(Prism::DefNode) }
            @guards << audit(path, method, node, parents, code)
          end
        end
        ["NilGuard"] + (block_given? ? yield(code, defs) : [])
      end
      sites = @guards.flat_map { _1[:reads] }
      { app: File.basename(root), methods: result[:methods], guards: @guards.size,
        outcomes: @guards.map { _1[:outcome] }.tally, reads: sites.size,
        requires: "ordinary nil? and !, indexed dispatch, no hidden local writes and stated source contracts",
        details: @guards }
    end

    # Only the specific call from a group_by block is covered. String#split
    # with a string separator yields a list of strings, possibly too short.
    def split_sources(defs)
      sources = {}
      defs.each do |d|
        next unless d.node.body
        GeneratedConstructors.walk(d.node.body) do |call, parents|
          next unless call.is_a?(Prism::CallNode) && !call.receiver && !call.block &&
                      call.arguments&.arguments&.one? && call.arguments.arguments.first.is_a?(Prism::LocalVariableReadNode)
          next if parents.any? { _1.is_a?(Prism::DefNode) || _1.is_a?(Prism::ClassNode) || _1.is_a?(Prism::ModuleNode) }
          group, block, stmts = parents.last(3)
          next unless group.is_a?(Prism::CallNode) && group.name == :group_by &&
                      block.is_a?(Prism::BlockNode) && stmts.is_a?(Prism::StatementsNode) && stmts.body.one?
          map = group.receiver
          next unless map.is_a?(Prism::CallNode) && map.name == :map && map.block.is_a?(Prism::BlockNode) &&
                      map.block.body.is_a?(Prism::StatementsNode) && map.block.body.body.one?
          split = map.block.body.body.first
          next unless split.is_a?(Prism::CallNode) && split.name == :split && !split.safe_navigation? && !split.block &&
                      split.arguments&.arguments&.one? && split.arguments.arguments.first.is_a?(Prism::StringNode)
          next unless block.parameters.is_a?(Prism::BlockParametersNode) && block.parameters.locals.empty?
          args = block.parameters.parameters&.requireds
          next unless args && args.size > 1 && args.all? { _1.is_a?(Prism::RequiredParameterNode) }
          pos = args.index { _1.name == call.arguments.arguments.first.name }
          next unless pos && args.count { _1.name == args[pos].name } == 1
          sources[[*d.key.take(2), call.name]] = { line: call.location.start_line, index: pos, file: d.file }
        end
      end
      sources
    end

    def source(method, name, parents)
      # Restrict producer recovery to an unconditional assignment in the
      # method prefix. Any other intervening write loses the source.
      root = parents[1]
      return [:unknown, nil] unless root && parents.first.equal?(method.body)
      # Modifier if evaluates the predicate before the textually earlier
      # assignment. Only inspect the predicate when the guard is in it.
      if (root.is_a?(Prism::IfNode) || root.is_a?(Prism::UnlessNode)) &&
         (parents.size == 2 || parents[2].equal?(root.predicate))
        root = root.predicate
      end
      return [:unknown, nil] if writes(root).include?(name)
      prior = method.body.body.take_while { !_1.equal?(parents[1]) }
      stmt = prior.reverse.find { writes(_1).include?(name) }
      if stmt.is_a?(Prism::LocalVariableWriteNode) && stmt.name == name
        rhs = stmt.value
        return [:header, nil] if rhs.slice == "request.referrer"
        callee = target(rhs)
        return [:summary, callee.id] if callee && @types[callee.id] == "String?"
      elsif !stmt && method.parameters&.requireds&.first&.name == name && @split[@current.key]
        return [:split, @split.fetch(@current.key)]
      end
      [:unknown, nil]
    end

    def audit(path, method, guard, parents, code)
      name = guard.receiver.name
      row = { file: path, method: method.name, local: name, line: guard.location.start_line,
              reads: [], outcome: :unsupported }
      return row unless @current && !guard.safe_navigation? && !guard.arguments && !guard.block &&
                        guard.receiver.depth.zero? && parents.none? { |p| boundary?(p) }
      expr = guard
      chain = parents.dup
      neg = chain.last.is_a?(Prism::CallNode) && chain.last.name == :! && chain.last.receiver.equal?(expr)
      expr = chain.pop if neg
      input, detail = source(method, name, parents)
      row.merge!(source: input, evidence: detail, outcome: :no_live_read)
      route(row, expr, chain, neg, code)
    end

    def route(row, expr, chain, required, code)
      # For || the RHS requires false, for && it requires true.
      while chain.last.is_a?(Prism::OrNode) || chain.last.is_a?(Prism::AndNode)
        op = chain.pop
        take = op.is_a?(Prism::AndNode)
        region(row, op.right, required, take, code) if op.left.equal?(expr)
        # Only the right operand can overwrite an already tested left
        # value. A write that produced the tested value precedes the test.
        return row unless take == required
        return row if op.left.equal?(expr) && writes(op.right).include?(row[:local])
        expr = op
      end
      cond = chain.pop
      return row unless (cond.is_a?(Prism::IfNode) || cond.is_a?(Prism::UnlessNode)) &&
                        cond.predicate.equal?(expr)
      other = cond.is_a?(Prism::UnlessNode) ? cond.else_clause : cond.subsequent
      yes = cond.statements
      no = other&.statements if other.is_a?(Prism::ElseNode)
      yes, no = no, yes if cond.is_a?(Prism::UnlessNode)
      region(row, yes, required, true, code)
      region(row, no, required, false, code)
      # Require a return on the opposite arm before checking later reads.
      stopped, live = required ? [no, yes] : [yes, no]
      return row unless stopped&.body&.last.is_a?(Prism::ReturnNode) &&
                        chain.last.is_a?(Prism::StatementsNode) && !other.is_a?(Prism::IfNode)
      effects = live ? writes(live) : []
      siblings = chain.last.body
      siblings.drop(siblings.index(cond) + 1).each do |stmt|
        region(row, stmt, required, required, code, effects)
        effects += writes(stmt)
        break if stmt.is_a?(Prism::ReturnNode)
      end
      row
    end

    def boundary?(node)
      %i[block_node lambda_node while_node until_node for_node class_node module_node
         singleton_class_node def_node rescue_node ensure_node].include?(node.type)
    end

    def region(row, node, neg, taken, code, effects = [])
      return unless node && neg == taken
      if node.is_a?(Prism::StatementsNode)
        node.body.each do |stmt|
          region(row, stmt, neg, taken, code, effects)
          break if stmt.is_a?(Prism::ReturnNode)
          effects += writes(stmt)
        end
        return
      end
      changes = effects + writes(node)
      return if changes.include?(row[:local])
      GeneratedConstructors.walk(node) do |read, parents|
        next unless read.is_a?(Prism::LocalVariableReadNode) && read.name == row[:local] &&
                    read.depth.zero? && parents.none? { boundary?(_1) }
        next if parents.last.is_a?(Prism::CallNode) && parents.last.name == :nil?
        emit(row, neg, taken, changes, code)
        row[:reads] << { line: read.location.start_line, offset: read.location.start_offset }
      end
    end

    def emit(row, neg, taken, changes, code)
      path = "⟨#{neg}, #{taken}, 0, [#{Array.new(changes.size, 1).join(', ')}]⟩"
      term = case row[:source]
             when :header then "fromText"
             when :split then "splitField"
             when :summary
               id = row[:evidence]
               "caller (reuse #{id} proof#{id})"
             else "nonNil"
             end
      row[:outcome] = row[:source] == :unknown ? :non_nil : :string
      proof = "NilGuard.#{term} #{path} (by decide)"
      proof += " (i := #{row[:evidence][:index]})" if row[:source] == :split
      code << "def guard#{@guards.size}_#{row[:reads].size} := #{proof}\n"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby nil_guards.rb APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::NilGuards.new.check(_1) })
end
