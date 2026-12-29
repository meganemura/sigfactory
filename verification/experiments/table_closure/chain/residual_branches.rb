# frozen_string_literal: true

require_relative "residual_tails"

module Chain
  class ResidualBranches < ResidualTails
    def self.leaves(n)
      case n
      when Prism::StatementsNode then leaves(n.body.last)
      when Prism::ElseNode then leaves(n.statements)
      when Prism::ParenthesesNode then leaves(n.body)
      when Prism::IfNode then leaves(n.statements) + leaves(n.subsequent)
      when Prism::UnlessNode then leaves(n.statements) + leaves(n.else_clause)
      else [n] end
    end

    def self.shape(body)
      status = super
      return status unless status == :if_node
      node = body.body.last
      exits = leaves(node)
      condition = node.predicate
      predicate = if Prism::CallNode === condition && !condition.receiver && condition.name == :block_given?
                    :block_presence
                  elsif Prism::LocalVariableWriteNode === condition && Prism::CallNode === condition.value && condition.value.name == :negotiate_format
                    :negotiation
                  else condition.type end
      { predicate: predicate, forms: exits.map { |n| n&.type || :implicit_nil }.uniq.sort,
        literal: exits.all? { |n| BasePremises.tags(n) } }
    end

    def self.measure(pairs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      caches = tables.map { {} }
      ResidualSends.report(pairs,projects,tables) do |i,id,calls,index,status|
        next unless status == :single
        trails = calls.map { |call| follow(call.name.to_s,index,dirs[i],gems[i],caches[i]) }
        next unless trails.all? { |shape,_| Hash === shape }
        trails.each_with_index do |(shape,depth),j|
          next unless shape[:predicate] == :block_presence
          block = calls[j].block
          shape = shape.merge(block: depth > 1 ? :indirect : !block ? :absent : Prism::BlockNode === block ? :present : :forwarded)
          trails[j] = [shape,depth]
        end
        yield i,id,calls,trails if block_given?
        groups[trails.map(&:first).uniq] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ResidualBranches.measure(quads.map { _1.take(2) },quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
