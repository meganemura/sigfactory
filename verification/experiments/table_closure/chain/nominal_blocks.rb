# frozen_string_literal: true

require_relative "nominal_closure"

module Chain
  class NominalBlocks < NominalClosure
    attr_reader :block_checks, :yield_sites
    attr_writer :trial_yield_results

    def block_result(owner,eigen,info,call)
      @block_checks ||= {}
      @block_checks[method_id(@key)] = :no_location
      throw :unknown unless Array === info && info[2] == call.name.to_s
      @block_checks[method_id(@key)] = :not_indexed
      dest = ["::#{owner}",eigen,info[2]]
      throw :unknown unless defs.key?(dest) && defs[dest].one?
      d = defs[dest].first
      line = d.location.start_line
      _,file,start = @locations.find { |limit,*| limit >= line }
      throw :unknown unless file && info[0] == "/runbox/app#{file}" && info[1] == line-start
      @block_checks[method_id(@key)] = :arguments
      params = d.parameters
      # A literal block is separate from the positional and keyword arguments.
      plain = call.copy(block: nil)
      throw :unknown unless Hash === nominal_bindings(params,plain)
      @block_checks[method_id(@key)] = :dependent
      throw :unknown unless Prism::StatementsNode === d.body
      nodes = ResponseRoute.nodes(d)
      throw :unknown if nodes.any? { |n| n != d && %i[def_node class_node module_node ensure_node lambda_node block_node].include?(n.type) }
      # Block-dependent results remain unknown in the official column.
      on_yield = lambda do
        (@yield_sites ||= Set.new) << [method_id(@key),call.location.start_offset]
        throw :unknown unless @trial_yield_results && Prism::BlockNode === call.block
        parts = ResponseRoute.nodes(call.block)
        throw :unknown if parts.any? { |n| %i[next_node break_node redo_node retry_node return_node
          yield_node rescue_node ensure_node lambda_node].include?(n.type) }
        @needs << :trial_yield_result
        independent(call.block.body)
      end
      values = nodes.grep(Prism::ReturnNode).reduce(independent(d.body,&on_yield)) do |set,r|
        set | independent(r,&on_yield)
      end
      @block_checks[method_id(@key)] = :resolved
      @needs << :body_identity << :ordinary_control
      values
    end

    def independent(node,&on_yield)
      case node
      when Prism::YieldNode then on_yield ? on_yield.call : throw(:unknown)
      when nil then Set["nil"]
      when Prism::StatementsNode then independent(node.body.last,&on_yield)
      when Prism::IfNode then independent(node.statements,&on_yield) | independent(node.subsequent,&on_yield)
      when Prism::UnlessNode then independent(node.statements,&on_yield) | independent(node.else_clause,&on_yield)
      when Prism::ElseNode then independent(node.statements,&on_yield)
      when Prism::CaseNode
        node.conditions.reduce(independent(node.else_clause,&on_yield)) { |out,c| out | independent(c.statements,&on_yield) }
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        throw :unknown if args.size > 1
        independent(args.first,&on_yield)
      else
        Set[LITERALS.fetch(node.type) { throw :unknown }]
      end
    end

    # A discarded top-level call cannot supply the normal result.
    def inline_block?(node)
      @iterating && (node.equal?(@allowed) || @discarded&.include?(node))
    end

    def evaluate(node)
      if @allowed && Prism::CallNode === node && node.block.equal?(@allowed)
        return dispatch("::Array",node) if Prism::ArrayNode === node.receiver && !node.safe_navigation?
        return dispatch("::Hash",node) if Prism::HashNode === node.receiver && !node.safe_navigation?
      end
      super
    end

    # A discarded conditional also discards the last value of each arm.
    def discarded_calls(node,used = true,out = [])
      case node
      when Prism::StatementsNode
        node.body.each { |stmt| discarded_calls(stmt,used && stmt.equal?(node.body.last),out) }
      when Prism::IfNode, Prism::UnlessNode, Prism::CaseNode
        node.compact_child_nodes.each { |child| discarded_calls(child,used,out) unless child.equal?(node.predicate) }
      when Prism::ElseNode, Prism::WhenNode
        discarded_calls(node.statements,used,out)
      when Prism::CallNode
        out << node unless used
      end
      out
    end

    def escaping_write?(node)
      return false unless node.type.to_s.match?(/variable_.*(write|target)/)
      # Prism depth counts scopes crossed to reach the binding.
      !(node.type.to_s.start_with?("local_variable_") && node.respond_to?(:depth) && node.depth.zero?)
    end

    def exits(d,key,rbs = nil)
      return super unless @iterating && Prism::StatementsNode === d.body
      # Branch selection cannot change the union of all normal exits.
      predicates = ResponseRoute.nodes(d).filter_map do |node|
        node.predicate if %i[if_node unless_node case_node].include?(node.type)
      end
      @discarded = (discarded_calls(d.body) + predicates).filter_map do |stmt|
        next unless Prism::CallNode === stmt && Prism::BlockNode === stmt.block
        next if ResponseRoute.nodes(stmt.block).any? do |n|
          %i[return_node yield_node].include?(n.type) || escaping_write?(n)
        end
        stmt.block
      end
      tail = d.body.body.last
      return super unless Prism::CallNode === tail && Prism::BlockNode === tail.block
      nodes = ResponseRoute.nodes(tail.block)
      return if nodes.any? { |n| %i[break_node return_node retry_node redo_node yield_node].include?(n.type) }
      return if nodes.any? { |n| escaping_write?(n) }
      @allowed = tail.block
      super
    ensure
      @discarded = @allowed = nil
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(5).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  rows = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  scans = []
  data = rows.map.with_index do |row,i|
    root,_,_,dir,gems = inputs[i]
    tree = Prism.parse(Input.read(root)).value
    audit = Chain::LateNames.new
    audit.inventory(dir,gems)
    p app: i, leaks: audit.leaks
    table = JSON.parse(File.read(File.join(dir,"out/table.json")))
    scans << Chain::NominalBlocks.new(table,audit.named)
    Chain::CaseStrings.extend_row(row,tree)
  end
  trial = data.map.with_index do |row,i|
    scans[i].apply(row,Prism.parse(Input.read(inputs[i].first)).value,Chain::NominalBlocks.locations(inputs[i].first),Chain::FixedContracts.load(inputs[i].first,inputs[i].last))
  end
  results = {original: Chain::PaidLimits.measure(data,nil),
             reserved: Chain::PaidLimits.measure(data,nil,reserved: 4),
             calls: Chain::PaidLimits.measure(trial,nil,reserved: 4)}
  p signatures: scans.flat_map { |s| s.contracts.values.flatten(1) }.uniq.size, direct: scans.sum { |s| s.contracts.size }, pending: scans.sum { |s| s.pending.size }
  projects = inputs.map { |args| args[2] }
  Chain::PaidLimits.report(data,results,projects)
  scans.each_with_index do |scan,i|
    labels = inventory(projects[i])
    graph = trial[i].first
    bound = scan.arguments.rows.keys.select { |id| graph.rows[id].equal?(scan.arguments.rows[id]) }
    results = graph.close.slice(*(scan.derived.keys | scan.body_added.keys | scan.contracts.keys | scan.added.keys | scan.returns.keys | bound))
    p app: i, verified: scan.verified.size, candidates: scan.arguments.rows.size,
      audit: results.map { |id,a| status,type = labels[id]; status == :typed ? (type == a.type ? :equal : :different) : status }.tally
  end
end
