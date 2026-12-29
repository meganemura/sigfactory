# frozen_string_literal: true

require_relative "block_forwarding"

module Chain
  class YieldPositions < BlockForwarding
    def self.position(node)
      case node
      when Prism::YieldNode then :result
      when Prism::StatementsNode then position(node.body.last)
      when Prism::ParenthesesNode then position(node.body)
      when Prism::LocalVariableWriteNode,Prism::InstanceVariableWriteNode then position(node.value)
      when Prism::ElseNode then position(node.statements)
      when Prism::IfNode,Prism::UnlessNode
        combine([node.statements,Prism::IfNode === node ? node.subsequent : node.else_clause])
      when Prism::BeginNode
        combine([node.statements,node.rescue_clause,node.else_clause])
      when Prism::RescueNode
        combine([node.statements,node.subsequent])
      when Prism::AndNode,Prism::OrNode
        combine([node.left,node.right])
      when Prism::CallNode
        :wrapped if Prism::BlockNode === node.block && position(node.block.body)
      end
    end

    def self.combine(nodes)
      values = nodes.map { |n| position(n) }
      %i[result wrapped].find { |kind| values.include?(kind) }
    end

    def self.shape(body)
      kind = super
      return kind unless kind == :yield_present
      exits = ResponseRoute.nodes(body).grep(Prism::ReturnNode).filter_map do |n|
        args = n.arguments&.arguments
        args.first if args&.one?
      end
      combine([body,*exits]) || :unresolved
    end

    def self.measure(*args)
      groups = Hash.new { |h,k| h[k] = Set.new }
      report(*args) do |i,id,entries|
        kind = %i[result wrapped unresolved].find do |status|
          allowed = %i[direct result wrapped unresolved].take_while { |k| k != status } + [status]
          entries.all? { |set| allowed.any? { |k| set.include?(k) } }
        end
        groups[kind] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),args[1])
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::YieldPositions.measure(quads.map { _1.take(2) },quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
