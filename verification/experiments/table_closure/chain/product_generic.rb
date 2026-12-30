# frozen_string_literal: true

require_relative "product_reverse"
require_relative "inherited_capacity"
require_relative "diagnostic_capacity"

module Chain
  class FixedContracts
    # Preserve the class arguments on intermediate receiver values. Method
    # type variables are bound independently and never filled by name.
    def generic_result(owner,eigen,message,receiver,actual,keywords,block)
      type = RBS::Parser.parse_type(receiver,require_eof: true)
      return unless RBS::Types::ClassInstance === type && !eigen
      return unless @env.class_decls.key?(type.name)
      definition = @builder.build_instance(type.name)
      params = definition.type_params
      return unless params.size == type.args.size
      method = definition.methods[message.to_sym]
      return unless method && method.defined_in.to_s == "::#{owner}"
      if @signature_dir
        return unless method.method_types.all? { |t| t.location&.buffer&.name.to_s.start_with?("#{@signature_dir}/") }
      end
      matches = select(method.method_types,actual.size,actual,keywords: keywords,
        block: block,intermediate: :signatures)
      return unless matches
      sub = RBS::Substitution.build(params,type.args)
      results = matches.map do |m|
        return unless (m.type_params.map(&:name) & params).empty?
        value = m.type.return_type.sub(sub)
        return unless value.free_variables.empty?
        value.to_s == "self" ? type : value
      end
      optional = implicit_nil(method)
      results << RBS::Parser.parse_type("nil") if matches.any? { |m| optional.include?(m) }
      [results,matches.map { |m| [owner,eigen,message,m.to_s] }]
    rescue RBS::BaseError, RBS::ParsingError
      nil
    end
  end

  class ProductGeneric < ProductExpression
    KINDS = %i[receiver complex_call call_result external_call].freeze

    def candidates(model,_paths)
      @method_keys = defs.keys.to_h { |key| [method_id(key),key] }
      model.targets.filter_map do |id|
        next unless id.start_with?("m:") && !model.missing.include?(id)
        [id,:direct] if model.graph.rows.fetch(id,[]).any? { |e| KINDS.include?(e.stop) }
      end.to_h
    end

    def members(type)
      return super unless RBS::Types::ClassInstance === type && !type.args.empty?
      throw :unknown unless type.free_variables.empty? && type.name.to_s.start_with?("::")
      throw :unknown if type.to_s.match?(/\b(?:top|untyped|Object|BasicObject|void|self|instance|class)\b/)
      throw :unknown unless @modules.dig(type.name.to_s.delete_prefix("::"),"class")
      [type.to_s]
    end

    def receiver_values(node)
      return evaluate(node) if Prism::CallNode === node
      super
    end

    def generic_dispatch(type,call)
      return unless @rbs && type.start_with?("::")
      bare = type.split("[",2).first
      owner,eigen,info = stable_entry(bare,call.copy(block: nil))
      args,keywords = contract_arguments(call)
      throw :unknown unless args
      inputs = [owner,eigen,call.name.to_s,type,args.map { |arg| LITERALS[arg.type] },keywords,!!call.block]
      result = if info == 0
                 @rbs.generic_result(*inputs)
               elsif Array === info && info[2] == call.name.to_s && info.first.to_s.start_with?("/runbox/gems/")
                 @rbs.gem_contract(info.first,owner,eigen,info[2]) { |bundle| bundle.generic_result(*inputs) }
               end
      return unless Array === result
      values,used = result
      parsed = values.flat_map { |v| members(v) }.to_set
      throw :unknown if parsed.empty?
      @needs.merge(%i[fixed_definitions rbs class_substitution])
      @signatures |= used
      parsed
    end

    def dispatch(type,call)
      generic_dispatch(type,call) || super(type.split("[",2).first,call)
    end

    def block_value(type,node)
      throw :unknown unless Prism::BlockNode === node.block
      throw :unknown if ResponseRoute.nodes(node.block).any? { |n| %i[break_node return_node redo_node retry_node].include?(n.type) }
      generic_dispatch(type,node) || super(type.split("[",2).first,node)
    end

    def evaluate_body(model,original)
      @original = original
      apply_external(model,original,{},{})
    end

    def replacement(id,edges,_index)
      key = @method_keys[id] || throw(:blocked,:alignment)
      flow = enter(key)
      gates = (@original.rows.fetch(id,[]) + edges).select { |e| e.kind == :gate }.uniq
      throw :blocked,:missing_fee unless gates.all? { |e| @reviews.include?(e.source) }
      req = %i[body_identity lexical_self exit_coverage]
      result = records(Edge.new(:return,nil,nil,nil,req,nil),flow.returns)
      throw :blocked,:no_signature unless result.any? { |e| e.requires.include?(:class_substitution) }
      unless edges.any? { |e| e.stop == :call_result } && !gates.empty?
        flow.returns.grep(Prism::CallNode).each_with_index do |_,i|
          gates << Edge.new(:gate,"dispatch:" + JSON.generate([id,"generic",i]),nil,nil,[],nil)
        end
      end
      throw :blocked,:missing_fee if gates.empty?
      (result + gates).uniq
    end
  end
end
class Chain::ProductGeneric
  def self.four(inputs)
    before,after,trials = [],[],[]
    Chain::ProductExternal.four(inputs) do |i,scan,_,model,paths,original,index,table,late,lines,pins|
      root,_,_,_,product = inputs[i]
      external = scan.apply_external(model,original,paths,index)
      binder = Chain::ProductBinding.read(root).verify(table,late,lines,rbs: pins)
      bound = binder.bind(external)
      expressions = Chain::ProductExpression.new(table,late).setup(Prism.parse(Input.read(root)).value,lines,pins)
      facts = JSON.parse(File.read(File.join(product,".sigfactory/facts.json")))
      expressions.readers(table,late,facts.fetch("models"),pins)
      previous = expressions.apply_external(bound,nil,{},index)
      pass = Chain::ProductPaths.new(table,late).setup(Prism.parse(Input.read(root)).value,lines,pins)
      pass.readers(table,late,facts.fetch("models"),pins)
      sliced = pass.apply_slices(previous,index)
      rev = Chain::ProductReverse.new(table,late).setup(Prism.parse(Input.read(root)).value,lines,pins)
      rev.readers(table,late,facts.fetch("models"),pins)
      reviewed = rev.apply_external(sliced,original,paths,index)
      before << reviewed
      inherited = Chain::InheritedCapacity.new(table,late)
      tree = Prism.parse(Input.read(root)).value
      inherited.scan(tree)
      trial,outcomes = inherited.trial(reviewed)
      trials << trial
      evaluator = Chain::ProductGeneric.new(table,late).setup(tree,lines,pins)
      evaluator.readers(table,late,facts.fetch("models"),pins)
      after << evaluator.evaluate_body(reviewed,original)
      yield i,after.last,original,tree,table,late,lines,pins,facts,paths,index if block_given?
      p parents: outcomes.values.tally, batches: evaluator.batches, stops: evaluator.failures.values.tally
    end
    p Chain::ProductBaseline.summary(before)
    old = Chain::ProductBaseline.measure(before)[1]
    witness = Chain::ProductBaseline.measure(after)
    p Chain::ProductBaseline.summary(after,witness: witness)
    p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size
    p inherited: Chain::ProductCapacity.report(trials)
    p Chain::DiagnosticCapacity.report(after,inputs.map { |row| row.fetch(4) })
    after
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  Chain::ProductGeneric.four(ARGV.each_slice(6).to_a)
end
