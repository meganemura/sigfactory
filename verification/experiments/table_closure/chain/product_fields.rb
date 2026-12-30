# frozen_string_literal: true

require_relative "product_blocks"

module Chain
  # Field identity follows the host object. A mixin can reach more
  # than one host and a parent method can run on subclass instances.
  class ProductFields < ProductShapes
    attr_reader :progress

    # Only a feasibility screen. A same-name definition is insufficient
    # to identify a call, and an implicit receiver may be rebound.
    def call_cohorts(model,paths,index)
      names = defs.keys.map(&:last).to_set
      groups = {hosts: Set.new, inline: Set.new}
      each_dispatch(model,paths,index) do |id,calls|
        groups[:hosts] << id if calls.any? { |c| !c.receiver || Prism::SelfNode === c.receiver }
        groups[:inline] << id if calls.any? { |c| names.include?(c.name.to_s) }
      end
      groups
    end

    def producer_cohorts(model,paths,index)
      names = Set.new
      @modules.each_value do |info|
        %w[own methods].each do |side|
          info.fetch(side,{}).each do |name,entry|
            names << name if Array === entry && entry[2] == name && entry.first.to_s.start_with?("/runbox/gems/")
          end
        end
      end
      groups = {gem_body: Set.new,local: Set.new}
      each_dispatch(model,paths,index) do |id,calls|
        groups[:gem_body] << id if calls.any? { |c| names.include?(c.name.to_s) }
        groups[:local] << id if calls.any? { |c| Prism::LocalVariableReadNode === c.receiver }
      end
      groups
    end

    def each_dispatch(model,paths,index)
      model.targets.each do |id|
        stops = model.graph.rows.fetch(id,[]).filter_map(&:stop)
        next if stops.empty? || !(stops - ProductReverse::DIRECT - [:call_result]).empty?
        expressions = if stops.include?(:call_result)
                        paths.fetch(id,[]).compact.map { |site| @calls[site[3].last] }
                      else
                        index.fetch(id,[]).filter_map do |_,site|
                          next unless site
                          _,type,start,finish = site
                          @roots[[[start,finish],type]]
                        end
                      end
        expressions.compact.each do |expr|
          calls = ResponseRoute.nodes(expr).grep(Prism::CallNode)
          yield id,calls
        end
      end
    end

    def apply_fields(model,original,group)
      @progress = {}
      @parents = {}.compare_by_identity
      @unsafe = Set.new
      defs.each do |key,bodies|
        bodies.each do |body|
          ResponseRoute.nodes(body).each do |node|
            node.compact_child_nodes.each { |child| @parents[child] = node }
            if Prism::CallNode === node && %i[instance_variable_set remove_instance_variable binding
              instance_exec instance_eval eval class_eval module_eval].include?(node.name)
              @unsafe << key.first
            end
          end
        end
      end
      targets = group.select do |id|
        model.targets.include?(id) && !model.missing.include?(id) && model.requirements.fetch(id).empty? &&
          model.graph.rows.fetch(id,[]).any?(&:stop)
      end
      apply_hints(model,original,targets.to_h { |id| [id,true] },[])
    end

    def replacement(id,edges,index)
      @current = id
      @progress[id] = :no_read
      @active_reads = Set.new
      out = super
      throw :blocked,:unrelated unless out.any? { |e| e.requires.include?(:reviewed_storage) }
      out << Edge.new(:gate,"dispatch:" + JSON.generate([id,"storage"]),nil,nil,[],nil)
      out
    end

    def family(node)
      @progress[@current] = :read
      throw :blocked,:singleton if @key[1]
      name = @key.first.delete_prefix("::")
      hosts = @descendants.fetch(name,[])
      throw :blocked,:host if hosts.empty?
      owners = hosts.flat_map { |h| @modules.fetch(h).fetch("objects") }.uniq.map { |o| "::#{o}" }
      throw :blocked,:dynamic if owners.any? { |o| @dynamic.include?(o) || @unsafe.include?(o) }
      throw :blocked,:writer if @writers.include?(node.name.to_s.delete_prefix("@"))
      owners
    end

    # Only a plain preceding statement can kill all incoming values.
    # Do not cross a send, condition, rescue or deferred block.
    def preceding(node)
      body = defs.fetch(@key).first.body
      return unless Prism::StatementsNode === body
      current = node
      until @parents[current].equal?(body)
        parent = @parents[current]
        return unless parent && (Prism::ReturnNode === parent || Prism::ArgumentsNode === parent ||
          (Prism::CallNode === parent && parent.receiver.equal?(current)) ||
          Prism::LocalVariableWriteNode === parent || Prism::InstanceVariableWriteNode === parent)
        current = parent
      end
      i = body.body.index(current)
      return unless i && i.positive?
      write = body.body[i-1]
      return unless Prism::InstanceVariableWriteNode === write && write.name == node.name
      @slices.fetch(@key).values[write.value]
    end

    def sources(node)
      owners = family(node)
      local = preceding(node)
      if local && !local.empty?
        @progress[@current] = :preceding
        return [local,[]]
      end
      ids = owners.map { |owner| "v:#{owner}#{node.name}" }.select do |id|
        @available.include?(id) || @stores.key?(id)
      end
      throw :blocked,:missing if ids.empty? || !ids.all? { |id| @available.include?(id) }
      @progress[@current] = :family
      [nil,ids]
    end

    def guard(node)
      throw :blocked,:recursive if @active_reads.include?(node)
      @active_reads << node
      begin
        yield
      ensure
        @active_reads.delete(node)
      end
    end

    def receiver_values(node)
      return evaluate(node) if Prism::InstanceVariableReadNode === node
      super
    end

    def evaluate(node)
      return super unless Prism::InstanceVariableReadNode === node
      guard(node) do
        local,ids = sources(node)
        @needs.merge(%i[fixed_definitions field_identity all_stores reviewed_storage])
        if local
          @needs << :dominating_write
          local.flat_map do |value|
            case value
            when ExitSlice::Param then fetch_types(parameter_id(@key,value.name)).to_a
            when :nil then ["nil"]
            when Prism::Node
              throw :unknown unless ProductCallers::TYPES.key?(value.type)
              [ProductCallers::TYPES.fetch(value.type)]
            else throw :unknown
            end
          end.to_set
        else
          @needs << :before_first_write
          types = ids.reduce(Set["nil"]) { |set,id| set | fetch_types(id) }
          @progress[@current] = :typed
          types
        end
      end
    end

    def records(edge,leaves)
      throw :blocked,:unreachable unless leaves && !leaves.empty?
      leaves.flat_map do |leaf|
        unless Prism::InstanceVariableReadNode === leaf || Prism::InstanceVariableOrWriteNode === leaf
          next super(edge,Set[leaf])
        end
        guard(leaf) do
          local,ids = sources(leaf)
          req = edge.requires | %i[fixed_definitions field_identity all_stores reviewed_storage]
          if local
            local.grep(Prism::CallNode).each do |call|
              @shape_calls << [call.location.start_offset,call.location.end_offset]
            end
            records(edge.with(requires: req | [:dominating_write]),local)
          else
            rows = ids.map { |id| edge.with(source: id,requires: req) }
            rows << edge.with(literal: "nil",requires: req | [:before_first_write])
          end
        end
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
    after << fields.apply_fields(before.last,original,groups.last[:fields])
    trials << fields.call_cohorts(after.last,paths,index)
    p batches: fields.batches, failures: fields.failures.values.tally, progress: fields.progress.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[hosts inline])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    fields: witness[1].values.count { |proof| proof.assumptions.include?(:reviewed_storage) }
end
