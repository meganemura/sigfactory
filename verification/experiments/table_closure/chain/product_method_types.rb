# frozen_string_literal: true

require_relative "product_outside"

module Chain
  class FixedContracts
    def argument_signatures(owner,eigen,message,argc,keywords)
      name = RBS::TypeName.parse("::#{owner}")
      return unless @env.class_decls.key?(name)
      definition = eigen ? @builder.build_singleton(name) : @builder.build_instance(name)
      method = definition.methods[message.to_sym]
      return unless method && method.defined_in == name
      if @signature_dir
        return unless method.method_types.all? { |m| m.location&.buffer&.name.to_s.start_with?("#{@signature_dir}/") }
      end
      matches = select(method.method_types,argc,[],keywords: keywords,intermediate: :signatures)
      return unless matches&.any? { |m| !m.type.return_type.free_variables.intersection(m.type_params.map(&:name).to_set).empty? }
      [matches,implicit_nil(method),definition.type_params]
    rescue RBS::BaseError
      nil
    end
  end

  module FormalPairs
    def pairs(function,args,kw)
      req = function.required_positionals
      trail = function.trailing_positionals
      opts = function.optional_positionals
      middle = args.size - req.size - trail.size
      rest = [middle-opts.size,0].max
      types = req + opts.take(middle) + Array.new(rest,function.rest_positionals) + trail
      positional = types.zip(args)
      keywords = kw.map do |name,expr|
        [function.required_keywords[name] || function.optional_keywords[name] || function.rest_keywords,expr]
      end
      positional + keywords
    end
  end

  class ProductMethodTypes < ProductPrefix
    attr_reader :attempts, :generic_sites, :solved

    def apply_arguments(model,original,paths,index,group)
      @attempts,@generic_sites,@solved = Set.new,Set.new,Set.new
      @depths,@resolved = Hash.new(0),Set.new
      @origins = Hash.new { |h,k| h[k] = Set.new }
      @completed = Set.new
      apply_hosts(model,original,paths,index,group)
    end

    def priced(id)
      @inferred = false
      result = super
      return result unless Array === result
      result if @inferred
    end

    def send_values(call,key,host,flow,last)
      prior = @frame
      @frame = [key,host,flow]
      super
    ensure
      @frame = prior
    end

    include FormalPairs

    # A nested occurrence must also contribute, even when a direct
    # argument supplied a value. Never guess a container conversion.
    def bind_formal(type,actuals,needed,bindings)
      return true unless type.free_variables.intersect?(needed)
      if RBS::Types::Variable === type
        bindings[type.name].merge(actuals)
        return true
      end
      return false unless RBS::Types::ClassInstance === type && %w[::Array ::Hash ::Set].include?(type.name.to_s)
      actuals.all? do |text|
        value = RBS::Parser.parse_type(text,require_eof: true)
        next false unless RBS::Types::ClassInstance === value && value.name == type.name &&
          value.args.size == type.args.size
        type.args.zip(value.args).all? do |formal,argument|
          alternatives = catch(:unknown) { members(argument) }
          alternatives && !alternatives.empty? && bind_formal(formal,alternatives,needed,bindings)
        end
      end
    end

    def instantiate(signature,args,kw,receiver,params)
      vars = signature.type_params.map(&:name)
      return if signature.type_params.any? { |p| p.upper_bound || p.lower_bound || p.default_type }
      return unless (vars & params).empty?
      f = signature.type
      result = f.return_type
      if !(result.free_variables & params.to_set).empty?
        parsed = RBS::Parser.parse_type(receiver,require_eof: true)
        return unless RBS::Types::ClassInstance === parsed && parsed.args.size == params.size
        result = result.sub(RBS::Substitution.build(params,parsed.args))
      end
      needed = result.free_variables
      return unless needed.subset?(vars.to_set)
      bindings = Hash.new { |h,k| h[k] = Set.new }
      pairs(f,args,kw).each do |param,expr|
        return unless param
        type = param.type
        next unless type.free_variables.intersect?(needed)
        values = yield expr
        return unless values && !values.empty?
        return unless bind_formal(type,values,needed,bindings)
      end
      return unless needed == bindings.keys.to_set
      bounds = bindings.values.map do |set|
        RBS::Parser.parse_type(set.to_a.sort.join(" | "),require_eof: true)
      end
      result = result.sub(RBS::Substitution.build(bindings.keys,bounds))
      return unless result.free_variables.empty?
      return [receiver] if result.to_s == "self"
      catch(:unknown) { members(result) }
    rescue RBS::ParsingError
      nil
    end

    def infer(entry,call,type)
      return unless @rbs && call.arguments
      args,keywords = contract_arguments(call)
      return unless args
      kw = {}
      if !keywords.empty?
        hash = expanded_call(call).arguments.arguments.last
        hash.elements.each { |p| kw[p.key.unescaped.to_sym] = p.value }
      end
      owner,eigen,info = entry
      name = call.name.to_s
      inputs = [owner,eigen,name,args.size,keywords]
      @attempts << @current
      found = if info == 0
                @rbs.argument_signatures(*inputs)
              elsif Array === info && info.first.to_s.start_with?("/runbox/gems/")
                @rbs.gem_contract(info.first,owner,eigen,name) { |bundle| bundle.argument_signatures(*inputs) }
              end
      return unless Array === found
      @generic_sites << @current
      matches,optional,params = found
      choices = @generic.fetch(type,Set[type])
      answers = Set.new
      matches.each do |signature|
        choices.each do |receiver|
          values = instantiate(signature,args,kw,receiver,params) do |expr|
            ProductCallers::TYPES.key?(expr.type) ? Set[ProductCallers::TYPES.fetch(expr.type)] : values(expr,*@frame)
          end
          throw :stop,:incomplete_argument unless values && !values.empty?
          answers.merge(values)
        end
        answers << "nil" if optional.include?(signature)
      end
      throw :stop,:return_shape if @final && !answers.all? { |v| Graph.exact?(v) || concrete_container?(v) }
      @solved << @current
      @inferred = @prefix = @used = true
      @needs << :method_substitution
      [:rbs,answers,matches.map { |m| [owner,eigen,name,m.to_s] }]
    end

    def concrete_container?(text)
      type = RBS::Parser.parse_type(text,require_eof: true)
      return false unless RBS::Types::ClassInstance === type && %w[::Array ::Set ::Hash].include?(type.name.to_s)
      return false unless type.args.size == (type.name.to_s == "::Hash" ? 2 : 1)
      type.args.all? do |argument|
        alternatives = catch(:unknown) { members(argument) }
        alternatives && alternatives.all? { |value| Graph.exact?(value) || concrete_container?(value) }
      end
    rescue RBS::ParsingError
      false
    end

    def result_for(entry,call,type)
      infer(entry,call,type) || super
    end
  end
end
if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before,after,groups,trials = [],[],[],[]
  Chain::ProductGeneric.four(inputs) do |i,model,original,tree,table,late,lines,pins,facts,paths,index|
    build = lambda do |klass|
      scan = klass.new(table,late).setup(tree,lines,pins)
      scan.readers(table,late,facts.fetch("models"),pins)
      scan
    end
    root,_,_,_,product = inputs[i]
    previous = build.call(Chain::ProductDiagnostics).apply_diagnostics(model,original,product)
    actual = build.call(Chain::ProductActuals).apply_actuals(previous,original,product,root)
    scan = build.call(Chain::ProductGenerated).read_generated(product)
    before << scan.apply_external(actual,original,paths,index)
    union = build.call(Chain::ProductUnion)
    extra = Chain::ProductCallers.read(root).auxiliary_sites
    before[-1] = union.apply_union(before.last,original,extra)
    shapes = build.call(Chain::ProductShapes)
    groups << shapes.cohorts
    before[-1] = shapes.apply_shapes(before.last,original,extra)
    blocks = build.call(Chain::ProductBlocks)
    before[-1] = blocks.apply_blocks(before.last,original,groups.last[:blocks])
    fields = build.call(Chain::ProductFields)
    before[-1] = fields.apply_fields(before.last,original,groups.last[:fields])
    trials << fields.call_cohorts(before.last,paths,index)
    hosts = build.call(Chain::ProductHosts)
    before[-1] = hosts.apply_hosts(before.last,original,paths,index,trials.last[:hosts])
    inline = build.call(Chain::ProductInline)
    before[-1] = inline.apply_inline(before.last,original,paths,index,trials.last[:inline])
    candidates = fields.producer_cohorts(before.last,paths,index)
    gems = build.call(Chain::ProductGemBodies)
    before[-1] = gems.apply_gems(before.last,original,paths,index,candidates[:gem_body])
    scan = build.call(Chain::ProductConsumers)
    before[-1] = scan.apply_consumers(before.last)
    uses = build.call(Chain::ProductUses)
    before[-1] = uses.apply_uses(before.last,extra)
    copies = build.call(Chain::ProductCopies)
    before[-1] = copies.apply_copies(before.last,extra)
    scan = build.call(Chain::ProductConsensus)
    before[-1] = scan.apply_consensus(before.last,original,paths,index)
    routes = build.call(Chain::ProductRoutes)
    before[-1] = routes.apply_routes(before.last,original,extra)
    prefix = build.call(Chain::ProductPrefix)
    before[-1] = prefix.apply_prefix(before.last,original,paths)
    outside = build.call(Chain::ProductOutside)
    before[-1] = outside.apply_outside(before.last,original,paths,index,inventory(product),root: root)
    trials[-1] = build.call(Chain::OutsideScreens).argument_groups(before.last,paths,index)
    method_types = build.call(Chain::ProductMethodTypes)
    after << method_types.apply_arguments(before.last,original,paths,index,trials.last[:arguments])
    p attempts: method_types.attempts.size, generic: method_types.generic_sites.size,
      solved: method_types.solved.size, batches: method_types.batches
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[arguments receiver])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    substituted: witness[1].values.count { |proof| proof.assumptions.include?(:method_substitution) }
end
