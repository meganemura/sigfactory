# frozen_string_literal: true

require_relative "product_fields"

module Chain
  class ProductHosts < ProductReverse
    attr_reader :counts

    def apply_hosts(model,original,paths,index,targets)
      @targets = targets
      @counts = {}
      @hosts = Hash.new { |h,k| h[k] = Set.new }
      @modules.each do |name,info|
        if info["class"]
          info.fetch("objects",[]).each { |owner| @hosts[owner] << [name,false] }
        end
        info.fetch("itself",[]).each { |owner| @hosts[owner] << [name,true] }
      end
      @excluded = Set.new
      defs.each_value do |bodies|
        bodies.each do |body|
          ResponseRoute.nodes(body).each do |node|
            next unless Prism::BlockNode === node || Prism::LambdaNode === node
            ResponseRoute.nodes(node).grep(Prism::CallNode).each { |c| @excluded << c }
          end
        end
      end
      @extra = Set.new
      @existing = model.graph.rows.keys.to_set
      copy = apply_external(model,original,paths,index)
      used = copy.graph.rows.values.flatten(1).filter_map(&:source).to_set & @extra
      used.each do |id|
        copy.prices[id] = :external
        copy.graph.add(id,:contract,stop: :outside)
      end
      copy
    end

    def candidates(model,paths)
      super.select { |id,_| @targets.include?(id) }
    end

    def priced(id)
      @fees = Set.new
      @used = false
      result = yield
      return result unless Array === result
      return nil unless @used
      @fees.each do |pos|
        token = "dispatch:" + JSON.generate([id,"host",pos])
        result << Edge.new(:gate,token,nil,nil,[],nil)
      end
      result.uniq
    end

    def rewrite(id,edges,sites)
      @path_positions = sites.to_a.compact.flat_map { |s| s[3] }.to_set
      priced(id) { super }
    end

    def replacement(id,edges,index)
      @path_positions = Set.new
      priced(id) { super }
    end

    def host_type(host)
      name,eigen = host
      eigen ? "singleton(::#{name})" : "::#{name}"
    end

    def owners(type)
      eigen = type.start_with?("singleton(")
      name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
      name = {"true"=>"TrueClass","false"=>"FalseClass","nil"=>"NilClass"}.fetch(name,name)
      throw :stop,:type unless @modules.dig(name,"class")
      (@descendants[name] | [name]).map { |n| [n,eigen] }
    end

    def known(id)
      types = catch(:unknown) { fetch_types(id) }
      throw :stop,:unknown unless types && !types.empty?
      types.include?("bool") ? (types - ["bool"]) | ["true","false"] : types
    end

    def within(key,host)
      frame = [key,host]
      throw :stop,:recursive if @stack.include?(frame) || @stack.size >= 32
      @stack << frame
      begin
        bodies = defs.fetch(key,[])
        throw :stop,:definition unless bodies.one?
        flow = @flows[key] ||= ExitSlice.analyze(bodies.first)
        throw :stop,:scope unless flow
        yield flow
      ensure
        @stack.delete(frame)
      end
    end

    def values(node,key,host,flow)
      leaves = flow.values[node]
      throw :stop,:missing unless leaves && !leaves.empty?
      leaves.reduce(Set.new) { |out,leaf| out | value(leaf,key,host,flow) }
    end

    def value(leaf,key,host,flow)
      case leaf
      when :nil then Set["nil"]
      when ExitSlice::Param then known(parameter_id(key,leaf.name))
      when Prism::SelfNode then Set[host_type(host)]
      when Prism::CallNode then send_values(leaf,key,host,flow,false)
      when Prism::InstanceVariableReadNode
        throw :stop,:field if host.last || key[1] || @dynamic.include?(key.first)
        @needs.merge(%i[all_stores field_identity before_first_write])
        known(field(key,leaf.name)) | ["nil"]
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        Set[seed(leaf,key,receiver: true) || throw(:stop,:constant)]
      else
        throw :stop,:expression unless Prism::Node === leaf
        Set[ProductCallers::TYPES.fetch(leaf.type) { throw :stop,:expression }]
      end
    end

    # One paid normal-return bound for a pinned definition. It can
    # transfer a final value but cannot identify a further receiver.
    def external_source(entry,call)
      owner,eigen,info = entry
      return unless @rbs && Array === info && info[2] == call.name.to_s &&
        info.first.to_s.start_with?("/runbox/gems/") && contract_arguments(call)
      return unless Array === @rbs.pinned_source(info.first)
      token = "external:" + JSON.generate([["::#{owner}",eigen,info[2]],nil])
      return if @existing.include?(token) && !@external.include?(token)
      @extra << token unless @existing.include?(token)
      token
    end

    def source_values(entry,call,target,result,_key,_host,_flow,last)
      @needs << :body_identity
      if last
        @links << result
        Set.new
      elsif @known.key?(result)
        known(result)
      else
        dest = ["::#{entry.first}",entry[1],call.name.to_s]
        within(dest,target) do |inner|
          throw :stop,:exit if inner.returns.empty?
          inner.returns.reduce(Set.new) { |set,v| set | value(v,dest,target,inner) }
        end
      end
    end

    def dispatch_position(call,_key)
      [call.location.start_offset,call.location.end_offset]
    end

    def check_family(_call,_targets) = nil

    def send_values(call,key,host,flow,last)
      throw :stop,:dynamic if call.block || call.attribute_write? || @excluded.include?(call) ||
        %i[method_missing send __send__ public_send eval initialize].include?(call.name)
      pos = dispatch_position(call,key)
      @fees << pos unless last || @path_positions.include?(pos)
      recv = call.receiver
      targets = if !recv || Prism::SelfNode === recv
                  @used = true
                  [host]
                else
                  types = values(recv,key,host,flow)
                  types.flat_map do |type|
                    if type == "nil" && call.safe_navigation?
                      [nil]
                    else
                      owners(type)
                    end
                  end.uniq
                end
      throw :stop,:empty if targets.empty?
      check_family(call,targets)
      plain = call.copy(flags: call.send(:flags) & ~Prism::CallNodeFlags::SAFE_NAVIGATION)
      targets.reduce(Set.new) do |out,target|
        next out | ["nil"] unless target
        entry = lookup(*target,call.name.to_s)
        throw :stop,:lookup unless @index.fetch(call.name.to_s,[]).include?(entry)
        kind,result,sigs = result_for(entry,plain,host_type(target))
        if kind == :constructor
          out | result
        elsif kind == :rbs
          @needs << :rbs
          @signatures |= sigs
          out | result
        elsif kind == :source
          out | source_values(entry,plain,target,result,key,host,flow,last)
        elsif last && (token = external_source(entry,plain))
          @links << token
          @needs << :external_coverage
          out
        else
          throw :stop,:contract
        end
      end
    end

    def reverse(call,key,id)
      @screen[id] = :syntax
      return unless Prism::CallNode === call
      owner = key.first.delete_prefix("::")
      hosts = @hosts[key[1] ? "<#{owner}>" : owner]
      @counts[id] = hosts.size
      @screen[id] = :host
      return if hosts.empty?
      @needs = Set[:fixed_definitions,:reviewed_dispatch,:receiver_ancestry,:host_coverage,
        :lexical_self,:binding_identity,:no_hidden_write,:ordinary_control,:exit_coverage]
      @dependencies,@signatures,@links = Set.new,[],Set.new
      @stack,@flows = Set.new,{}
      result = catch(:stop) do
        hosts.reduce(Set.new) do |out,host|
          within(key,host) { |flow| out | send_values(call,key,host,flow,true) }
        end
      end
      if Symbol === result
        @screen[id] = result
        return
      end
      @screen[id] = :verified
      [result,@dependencies,@needs,@signatures,@links]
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
    after << hosts.apply_hosts(before.last,original,paths,index,trials.last[:hosts])
    p batches: hosts.batches, stages: hosts.screen.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[hosts inline])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    hosts: witness[1].values.count { |proof| proof.assumptions.include?(:host_coverage) }
end
