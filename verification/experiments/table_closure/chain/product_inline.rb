# frozen_string_literal: true

require_relative "product_hosts"

module Chain
  class ProductInline < ProductHosts
    Context = Data.define(:bindings,:key,:host,:flow)
    attr_reader :visits, :substitutions

    def apply_inline(model,original,paths,index,targets)
      @visits = Hash.new(0)
      @substitutions = Set.new
      @contexts = {}
      @paths = {}
      apply_hosts(model,original,paths,index,targets)
    end

    def priced(id)
      @current = id
      @inlined = false
      @work = 0
      result = super
      return result unless Array === result
      @inlined ? result : nil
    end

    def result_for(entry,call,type)
      owner,eigen,info = entry
      return super unless Array === info && info.first.to_s.start_with?("/runbox/app/")
      key = ["::#{owner}",eigen,call.name.to_s]
      bodies = defs.fetch(key,[])
      throw :stop,:definition unless bodies.one?
      line = bodies.first.location.start_line
      _,file,start = @locations.find { |limit,*| limit >= line }
      throw :stop,:location unless file && info.take(2) == ["/runbox/app#{file}",line-start]
      throw :stop,:binding unless Hash === nominal_bindings(bodies.first.parameters,call)
      [:source,method_id(key)]
    end

    def literal_truth(node)
      return false if node == :nil || Prism::NilNode === node || Prism::FalseNode === node
      return true if Prism::Node === node && ProductCallers::TYPES.key?(node.type)
      nil
    end

    def compatible_paths(key,bindings,caller,inner)
      fixed = {}
      bindings.each do |name,(mode,node)|
        next unless node
        roots = mode == :default ? [node] : caller.values[node]
        next unless roots && !roots.empty?
        alternatives = roots.map { |v| literal_truth(v) }.uniq
        fixed[ExitSlice::Param.new(name)] = alternatives.first if alternatives.size == 1 && !alternatives.first.nil?
      end
      return [inner] if fixed.empty?
      paths = @paths[key] ||= BranchSlice.paths(defs.fetch(key).first)
      return [inner] unless paths
      selected = paths.reject do |path|
        fixed.any? { |param,truth| path.truths.key?(param) && path.truths[param] != truth }
      end
      throw :stop,:branch if selected.empty?
      @needs << :branch_coverage if selected.size < paths.size
      selected
    end

    def source_values(entry,call,target,_result,key,host,flow,last)
      dest = ["::#{entry.first}",entry[1],call.name.to_s]
      bindings = nominal_bindings(defs.fetch(dest).first.parameters,call)
      throw :stop,:binding unless Hash === bindings
      @used = @inlined = true
      @needs.merge(%i[body_identity argument_binding call_context])
      @visits[@current] += 1
      within(dest,target) do |inner|
        throw :stop,:exit if inner.returns.empty?
        frame = [dest,target]
        @contexts[frame] = Context.new(bindings,key,host,flow)
        begin
          compatible_paths(dest,bindings,flow,inner).reduce(Set.new) do |answers,path|
            @work += 1
            throw :stop,:limit if @work > 4096
            throw :stop,:exit if path.returns.empty?
            path.returns.reduce(answers) do |set,leaf|
              set | exit_values(leaf,dest,target,path,last)
            end
          end
        ensure
          @contexts.delete(frame)
        end
      end
    end

    def value(leaf,key,host,flow)
      return super unless ExitSlice::Param === leaf && @contexts.key?([key,host])
      substitute(leaf,key,host,false)
    end

    def exit_values(leaf,key,host,flow,last)
      if ExitSlice::Param === leaf
        return substitute(leaf,key,host,last) if @contexts.key?([key,host])
        id = parameter_id(key,leaf.name)
        if last && !@known.key?(id) && @available.include?(id)
          @links << id
          return Set.new
        end
      end
      if Prism::CallNode === leaf
        pos = [leaf.location.start_offset,leaf.location.end_offset]
        @fees << pos unless @path_positions.include?(pos)
        return send_values(leaf,key,host,flow,last)
      end
      answer = value(leaf,key,host,flow)
      throw :stop,:type if last && !answer.all? { |t| Graph.exact?(t) }
      answer
    end

    # Follow a formal only if a reachable exit uses it. Its actual is
    # evaluated in the caller's frame, even when both names coincide.
    def substitute(leaf,key,host,last)
      @substitutions << @current
      context = @contexts.fetch([key,host])
      mode,node = context.bindings.fetch(leaf.name) { throw :stop,:binding }
      if mode == :default
        return Set[ProductCallers::TYPES.fetch(node.type) { throw :stop,:default }]
      end
      throw :stop,:binding unless mode == :actual && node
      roots = context.flow.values[node]
      throw :stop,:actual unless roots && !roots.empty?
      roots.reduce(Set.new) do |set,v|
        set | exit_values(v,context.key,context.host,context.flow,last)
      end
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
    after << inline.apply_inline(before.last,original,paths,index,trials.last[:inline])
    trials[-1] = fields.producer_cohorts(after.last,paths,index)
    p batches: inline.batches, stages: inline.screen.values.tally, entered: inline.visits.size, substituted: inline.substitutions.size
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[gem_body local])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    inline: witness[1].values.count { |proof| proof.assumptions.include?(:call_context) }
end
