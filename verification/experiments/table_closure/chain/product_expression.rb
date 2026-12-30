# frozen_string_literal: true

require_relative "product_binding"
require_relative "product_capacity"

module Chain
  class ProductExpression < ProductExternal
    KINDS = %i[receiver complex_call].freeze

    def candidates(model,_paths)
      model.targets.filter_map do |id|
        next if model.missing.include?(id)
        stops = model.graph.rows.fetch(id,[]).filter_map(&:stop)
        [id,:direct] if !stops.empty? && (stops-KINDS).empty?
      end.to_h
    end

    def receiver_values(node)
      if Prism::ParenthesesNode === node
        throw :unknown unless Prism::StatementsNode === node.body && node.body.body.one?
        return receiver_values(node.body.body.first)
      end
      super
    end

    def block_value(type,node)
      throw :unknown unless Prism::BlockNode === node.block
      throw :unknown if ResponseRoute.nodes(node.block).any? do |n|
        %i[break_node return_node redo_node retry_node].include?(n.type)
      end
      # Remove the block for definition lookup only. Overload selection
      # must retain it, and the result must not depend on a type variable.
      plain = node.copy(block: nil)
      owner,eigen,info = stable_entry(type,plain)
      @needs << :fixed_definitions
      args,kw = contract_arguments(node)
      throw :unknown unless args
      if info == 0 && @rbs
        types,used = @rbs.resolve(owner,eigen,node.name.to_s,args.size,
          args.map { |n| LITERALS[n.type] },keywords: kw,block: true,receiver: type)
        throw :unknown unless types
        @needs << :rbs
        @signatures |= used
        return types
      end
      dest, = indexed_target(type,plain,@locations)
      throw :unknown unless dest
      @needs << :body_identity
      fetch_types(method_id(dest))
    end

    def evaluate(node)
      return super unless Prism::CallNode === node &&
        (node.safe_navigation? || node.attribute_write? || node.block)
      throw :unknown if Requirements::REFLECTION.include?(node.name)
      if node.attribute_write?
        args = node.arguments&.arguments
        throw :unknown if node.block || !args || args.empty? ||
          args.any? { |a| %i[splat_node forwarding_arguments_node keyword_hash_node].include?(a.type) }
        @needs << :assignment_value
        result = receiver_values(args.last)
        return node.safe_navigation? ? result | ["nil"] : result
      end
      recv = node.receiver
      types = if !recv || Prism::SelfNode === recv
                throw :unknown unless @modules.dig(@key.first.delete_prefix("::"),"class")
                Set[@key[1] ? "singleton(#{@key.first})" : @key.first]
              elsif Prism::ConstantReadNode === recv || Prism::ConstantPathNode === recv
                Set[seed(recv,@key,receiver: true) || throw(:unknown)]
              else
                receiver_values(recv)
              end
      throw :unknown if types.empty?
      types = (types - ["bool"]) | ["true","false"] if types.include?("bool")
      plain = node.copy(flags: node.send(:flags) & ~Prism::CallNodeFlags::SAFE_NAVIGATION)
      types.reduce(Set.new) do |out,type|
        if node.safe_navigation? && type == "nil"
          out | ["nil"]
        else
          out | (node.block ? block_value(type,plain) : dispatch(type,plain))
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before,after = [],[]
  Chain::ProductExternal.four(inputs) do |i,scan,_,model,paths,original,index,table,late,lines,pins|
    root,_,_,_,product = inputs[i]
    external = scan.apply_external(model,original,paths,index)
    binder = Chain::ProductBinding.read(root).verify(table,late,lines,rbs: pins)
    before << binder.bind(external)
    expressions = Chain::ProductExpression.new(table,late).setup(Prism.parse(Input.read(root)).value,lines,pins)
    facts = JSON.parse(File.read(File.join(product,".sigfactory/facts.json")))
    expressions.readers(table,late,facts.fetch("models"),pins)
    after << expressions.apply_external(before.last,nil,{},index)
    p batches: expressions.batches, failed: expressions.failures.values.tally
  end
  trials,counts,charges = before.map { |m| Chain::ProductCapacity.entries(m) }.transpose
  p entries: counts.sum, charges: charges.sum, bound: Chain::ProductCapacity.report(trials)
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size
end
