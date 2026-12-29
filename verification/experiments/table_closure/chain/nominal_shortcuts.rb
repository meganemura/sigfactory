# frozen_string_literal: true

require_relative "nominal_blocks"

module Chain
  class NominalShortcuts < NominalBlocks
    attr_reader :attempts

    def evaluate(node)
      return super unless @iterating && Prism::CallNode === node &&
        (node.safe_navigation? || node.attribute_write?)
      throw :unknown if node.block
      @attempts ||= {}
      id = method_id(@key)
      @attempts[id] = :receiver
      if node.safe_navigation?
        receivers = receiver_values(node.receiver)
        nils = receivers.intersection(Set["nil","::NilClass"])
        receivers = receivers - nils
        return Set["nil"] if receivers.empty?
      end
      result = nils && !nils.empty? ? Set["nil"] : Set.new
      if node.attribute_write?
        # Ruby returns the assignment RHS on normal completion even
        # when the writer body itself returns a different value.
        @attempts[id] = :rhs
        rhs = node.arguments&.arguments&.last
        throw :unknown unless rhs
        result.merge(evaluate(rhs))
      else
        @attempts[id] = :dispatch
        throw :unknown if %i[method_missing send public_send __send__ eval initialize].include?(node.name)
        plain = node.copy(flags: 0) # Only argument shape is inspected after the nil split.
        receivers = (receivers - ["bool"]) | ["true","false"] if receivers.include?("bool")
        receivers.each { |type| result.merge(dispatch(type,plain)) }
      end
      @attempts[id] = :evaluated
      result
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
    scans << Chain::NominalShortcuts.new(table,audit.named)
    Chain::CaseStrings.extend_row(row,tree)
  end
  trial = data.map.with_index do |row,i|
    scans[i].apply(row,Prism.parse(Input.read(inputs[i].first)).value,Chain::NominalShortcuts.locations(inputs[i].first),Chain::FixedContracts.load(inputs[i].first,inputs[i].last))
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
