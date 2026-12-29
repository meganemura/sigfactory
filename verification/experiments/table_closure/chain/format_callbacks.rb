# frozen_string_literal: true

require_relative "residual_branches"

module Chain
  class FormatCallbacks < ResidualBranches
    def self.scan(call)
      return [:indirect] unless call.name == :respond_to
      block = call.block
      return [:other] unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters
      params = block.parameters.parameters
      return [:other] unless params && params.requireds.one? && Prism::RequiredParameterNode === params.requireds.first
      name = params.requireds.first.name
      return [:other] unless Prism::StatementsNode === block.body
      block.body.body.map do |stmt|
        next :dynamic unless Prism::CallNode === stmt && Prism::LocalVariableReadNode === stmt.receiver &&
          stmt.receiver.name == name && !stmt.safe_navigation? && !stmt.attribute_write?
        next :bare unless stmt.block
        next :forward unless Prism::BlockNode === stmt.block
        body = stmt.block.body
        next :control if body && ResponseRoute.nodes(body).any? { |n| %i[return_node break_node next_node].include?(n.type) }
        next :literal if BasePremises.tags(body)
        next :send if Prism::StatementsNode === body && Prism::CallNode === body.body.last
        :unknown
      end
    end

    def self.audit(*args)
      groups = Hash.new { |h,k| h[k] = Set.new }
      measure(*args) do |i,id,calls,trails|
        next unless trails.all? { |shape,_| shape[:predicate] == :negotiation }
        forms = calls.each_with_index.flat_map { |call,j| trails[j].last == 1 ? scan(call) : [:indirect] }
        groups[forms.uniq.sort] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),args[1])
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::FormatCallbacks.audit(quads.map { _1.take(2) },quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
