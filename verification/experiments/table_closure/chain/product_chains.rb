# frozen_string_literal: true

require_relative "product_callers"
require_relative "product_sites"

module Chain
  class ProductChains < CallerExpression
    attr_reader :barriers, :round_sizes, :receiver_bounds, :proofs_used

    def setup(tree,lines,rbs)
      prepare(tree,lines,rbs)
      @calls = {}
      @roots = {}
      ResponseRoute.nodes(tree).each do |node|
        loc = node.location
        @calls[[loc.start_offset,loc.end_offset]] = node if Prism::CallNode === node
        @roots[[[loc.start_offset,loc.end_offset],node.type]] = node
      end
      @descendants = Hash.new { |h,k| h[k] = [] }
      @modules.each do |name,info|
        next unless info["class"]
        info.fetch("objects",[]).each { |owner| @descendants[owner] << name }
      end
      self
    end

    # Reject the whole union on an unrepresentable arm. Erasure of
    # container parameters is permitted for lookup only.
    def members(type)
      case type
      when RBS::Types::Union then type.types.flat_map { |arm| members(arm) }
      when RBS::Types::Optional then members(type.type) + ["nil"]
      when RBS::Types::ClassInstance
        name = type.name.to_s
        throw :unknown unless name.start_with?("::") && @modules.dig(name.delete_prefix("::"),"class")
        throw :unknown unless Graph.exact?(name) || %w[::Array ::Hash ::Set].include?(name)
        [name]
      else
        throw :unknown unless %w[true false bool nil].include?(type.to_s)
        [type.to_s]
      end
    end

    def fetch_types(id)
      proof = @known[id]
      throw :unknown unless proof && proof.decisions.subset?(@reviews)
      # A later direct decision on the intermediate slot could select a
      # different type. Pin the proof leaves instead of using its availability.
      @dependencies.merge(proof.products)
      @dependencies.merge(proof.decisions)
      @needs.merge(proof.assumptions)
      proof.types.flat_map do |text|
        throw :unknown unless String === text
        members(RBS::Parser.parse_type(text,require_eof: true))
      end.to_set
    rescue RBS::ParsingError
      throw :unknown
    end

    def stable_entry(type,call)
      throw :unknown if call.block || call.safe_navigation? || call.attribute_write? ||
        %i[eval send __send__ public_send method_missing initialize].include?(call.name)
      singleton = type.start_with?("singleton(")
      name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
      name = {"nil"=>"NilClass","true"=>"TrueClass","false"=>"FalseClass"}.fetch(name,name)
      message = call.name.to_s
      entry = lookup(name,singleton,message)
      throw :unknown unless entry
      unless singleton
        throw :unknown unless @modules.dig(name,"class")
        throw :unknown unless @descendants[name].all? { |c| lookup(c,false,message) == entry }
        @needs << :receiver_ancestry
      end
      entry
    end

    def dispatch(type,call)
      stable_entry(type,call)
      super
    end

    # An unknown final value can still be transferred from a verified
    # source. It cannot be used for a further dispatch until it is known.
    def terminal(type,call)
      owner,eigen,info = stable_entry(type,call)
      dest, = indexed_target(type,call,@locations)
      if dest && @available.include?(method_id(dest))
        @needs << :body_identity
        return method_id(dest)
      end
      return unless Array === info && info[2] == call.name.to_s && info.first.to_s.start_with?("/runbox/gems/")
      return unless @rbs.respond_to?(:pinned_source) && Array === @rbs.pinned_source(info.first)
      token = "external:" + JSON.generate([["::#{owner}",eigen,info[2]],nil])
      return unless @external.include?(token)
      @needs << :external_coverage
      token
    end

    def path(site,id,index)
      request,key,offset,positions = site
      source,_,syntax,_,_,messages = request
      calls = positions.map { |pos| @calls.fetch(pos) }
      return unless calls.map { |call| call.name.to_s } == messages
      root = @roots[[offset,syntax]]
      return unless root && defs.fetch(key,[]).one?
      @key = key
      @locals = {}
      body = defs.fetch(key).first
      nodes = ResponseRoute.nodes(body)
      if nodes.grep(Prism::CallNode).any? { |n| Requirements::REFLECTION.include?(n.name) }
        @barriers[id] = :reflection
        return
      end
      @written = @rebound = nodes.filter_map do |n|
        n.name if n.type.to_s.match?(/local_variable_.*(write|target)/)
      end.to_set
      @needs = Set[:fixed_definitions,:body_identity,:binding_identity,:no_hidden_write]
      @dependencies = Set.new
      @signatures = []
      stage = :root
      catch(:unknown) do
        values = if source && source.start_with?("p:","v:")
                   if source.start_with?("p:")
                     throw :unknown unless Prism::LocalVariableReadNode === root && root.depth.zero? &&
                       !@written.include?(root.name) && parameter_id(key,root.name) == source
                   end
                   if source.start_with?("v:")
                     throw :unknown unless Prism::InstanceVariableReadNode === root && field(key,root.name) == source
                     throw :unknown if key[1] || @dynamic.include?(key.first)
                     @needs.merge(%i[field_identity all_stores after_initialization])
                   end
                   fetch_types(source)
                 else
                   receiver_values(root)
                 end
        links = Set.new
        calls.each_with_index do |call,j|
          throw :unknown if values.empty?
          values = (values - ["bool"]) | ["true","false"] if values.include?("bool")
          @receiver_bounds[[id,index,j]] = values
          stage = j.zero? ? :first_send : :later_send
          values = values.reduce(Set.new) do |out,t|
            if j == calls.size-1
              result = catch(:unknown) { dispatch(t,call) }
              if result && !result.empty? && result.all? { |v| Graph.exact?(v) }
                out | result
              else
                links << (terminal(t,call) || throw(:unknown))
                out
              end
            else
              out | dispatch(t,call)
            end
          end
        end
        stage = :unusable
        throw :unknown if values.empty? && links.empty?
        return [values,@dependencies,@needs,@signatures,links]
      end
      @barriers[id] = stage
      nil
    end

    def rewrite(id,edges,sites)
      @barriers[id] = :alignment
      return unless sites && sites.all?
      inputs = edges.select { |e| e.requires.include?(:free_result) || e.stop == :receiver }
      return unless inputs.size == sites.size && !inputs.empty?
      keys = sites.each_with_index.flat_map { |s,i| PathPrice.keys(id,i,s.first,false) }
      gates,rest = edges.partition { |e| e.kind == :gate }
      return unless gates.map(&:source).sort == keys.sort
      result = rest.reject { |e| inputs.include?(e) }
      return if result.any?(&:stop)
      signatures = []
      inputs.each_with_index do |e,i|
        return unless e.source == sites[i].first.first
        # Matching inner sends cannot discharge an outer argument transfer.
        if e.requires.include?(:dispatch) && !e.requires.include?(:fixed_definitions)
          token = "dispatch:" + JSON.generate([id,edges.index { |item| item.equal?(e) }])
          result << Edge.new(:gate,token,nil,nil,[],nil)
        end
        answer = path(sites[i],id,i)
        return unless answer
        types,deps,needs,used,links = answer
        signatures |= used
        req = (e.requires - [:free_result]) | needs.to_a
        deps.each { |k| result << Edge.new(:receiver_evidence,k,nil,nil,[],nil) }
        links.each { |k| result << Edge.new(e.kind,k,nil,nil,req,nil) }
        types.each { |t| result << Edge.new(e.kind,nil,t,nil,req,nil) }
      end
      @proofs_used[id] = signatures
      @barriers.delete(id)
      result
    end

    def apply_paths(row,inventory,sites)
      graph,*rest = row
      @available = row[1].to_set
      @external = row[2].to_set
      copy = Graph.new
      copy.rows.merge!(graph.rows)
      rest[2] = rest[2].to_set.dup
      data = [copy,*rest]
      @receiver_bounds,@proofs_used,@barriers,@round_sizes = {},{},{},[]
      model = ProductBaseline.new(data,inventory)
      pending = model.targets.select do |id|
        stops = model.graph.rows.fetch(id,[]).filter_map(&:stop)
        !stops.empty? && (stops - %i[receiver call_result]).empty?
      end.to_set
      loop do
        @reviews = model.prices.select { |_,kind| kind == :review }.keys.to_set
        @known = model.replay(@reviews,all: true)
        batch = pending.filter_map do |id|
          edges = rewrite(id,copy.rows.fetch(id),sites[id])
          [id,edges] if edges
        end.to_h
        break if batch.empty?
        @round_sizes << batch.size
        pending.subtract(batch.keys)
        batch.each_value do |edges|
          edges.each do |e|
            next unless e.kind == :gate && e.source.start_with?("dispatch:")
            copy.add(e.source,:review,stop: :outside) if rest[2].add?(e.source)
          end
        end
        copy.rows.merge!(batch)
        model = ProductBaseline.new(data,inventory)
      end
      model
    end
  end
end

module Chain
  class ProductChains
    # An upper bound on a receiver is not proof of a finite set of
    # concrete classes. Report the old finite screen separately.
    def receiver_cohort(before,sites)
      graph,ids,_,fees = before
      diagnostic = dup
      diagnostic.instance_variable_set(:@receiver_bounds,{})
      diagnostic.instance_variable_set(:@barriers,{})
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        gates = graph.rows.fetch(id,[]).filter_map { |e| e.source if fees.include?(e.source) }
        next if gates.empty?
        rows = sites.fetch(id,[])
        next [id,:unmapped] if rows.empty? || rows.any?(&:nil?)
        checks = rows.each_with_index.flat_map { |s,j| PathPrice.keys(id,j,s.first,false) }
        next [id,:unmapped] unless checks.sort == gates.sort
        prior = rows.all? { |s| s[3].one? && !s[4].empty? && !s[4].include?(:unknown) }
        rows.each_with_index { |s,j| diagnostic.path(s,id,j) }
        bounds = rows.each_with_index.flat_map do |s,j|
          s[3].each_index.map { |step| diagnostic.receiver_bounds[[id,j,step]] }
        end
        state = if bounds.any?(&:nil?) then :unknown
                elsif bounds.any? { |b| b.size > 1 } then :multiple
                else :single
                end
        # Only count exhaustively known values. In particular a product
        # class bound does not rule out subclasses. Preserve the previous
        # literal proof independently of the new evaluator.
        precise = rows.each_with_index.all? do |site,j|
          site[3].each_index.all? do |step|
            b = diagnostic.receiver_bounds[[id,j,step]]
            literal = step.zero? && !site[4].empty? && !site[4].include?(:unknown)
            literal || (b && !b.empty? && b.all? do |t|
              %w[nil true false].include?(t) ||
                (step.zero? && %i[constant_read_node constant_path_node].include?(site.first[2]) &&
                 t.start_with?("singleton("))
            end)
          end
        end
        [id,[prior,state,precise]]
      end.to_h
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "product_holdout"
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before = Chain::ProductRun.graphs(inputs,with_a: false)
  rows = Chain::ProductRun.graphs(inputs)
  cohort = []
  models = inputs.each_with_index.map do |(root,lookup,dir,gems,project,_),i|
    inv = inventory(project)
    audit = Chain::LateNames.new
    audit.inventory(dir,gems)
    table = JSON.parse(File.read(File.join(dir,"out/table.json")))
    lines = Chain::NominalCalls.locations(root)
    rbs = Chain::FixedContracts.load(root,gems)
    callers = Chain::ProductCallers.read(root).verify(table,audit.named,lines,rbs: rbs)
    row = callers.apply(rows.fetch(i),inv)
    sites = Chain::ProductSites.collect_positions(root,lookup)
    scan = Chain::ProductChains.new(table,audit.named).setup(Prism.parse(Input.read(root)).value,lines,rbs)
    model = scan.apply_paths(row,inv,sites)
    cohort.concat(scan.receiver_cohort(before.fetch(i),sites).values)
    p barriers: scan.barriers.values.tally, rounds: scan.round_sizes
    p Chain::ProductHoldout.check(scan,row,inv,sites)
    model
  end
  raise "cohort drift" unless cohort.size == 898 && models.sum { |m| m.slots.size } == 3934
  p cohort: cohort.tally
  p Chain::ProductBaseline.summary(models)
  p Chain::ProductOpportunities.bounds(models)
end
