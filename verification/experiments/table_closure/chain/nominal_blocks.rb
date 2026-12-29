# frozen_string_literal: true

require_relative "nominal_closure"

module Chain
  class NominalBlocks < NominalClosure
    # Only the terminal block of an ordinary call may be ignored. A
    # control transfer can bypass the signature's normal result.
    def inline_block?(node)
      @iterating && node.equal?(@allowed)
    end

    def evaluate(node)
      if @allowed && Prism::CallNode === node && node.block.equal?(@allowed)
        return dispatch("::Array",node) if Prism::ArrayNode === node.receiver && !node.safe_navigation?
        return dispatch("::Hash",node) if Prism::HashNode === node.receiver && !node.safe_navigation?
      end
      super
    end

    def exits(d,key,rbs = nil)
      return super unless @iterating && Prism::StatementsNode === d.body
      tail = d.body.body.last
      return super unless Prism::CallNode === tail && Prism::BlockNode === tail.block
      nodes = ResponseRoute.nodes(tail.block)
      return if nodes.any? { |n| %i[break_node return_node retry_node redo_node yield_node].include?(n.type) }
      return if nodes.any? { |n| n.type.to_s.match?(/variable_.*(write|target)/) }
      @allowed = tail.block
      super
    ensure
      @allowed = nil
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
