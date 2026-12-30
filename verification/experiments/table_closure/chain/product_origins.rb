# frozen_string_literal: true

require_relative "origin_flow"
require_relative "product_slices"
require_relative "reflected_dispatch"
require_relative "yield_origins"

module Chain
  class ProductOrigins < ProductSlices
    include YieldOrigins
    attr_reader :growth, :reader_checks, :final_flow

    def readers(table,late,models,pins)
      @reader_checks = {}
      @schemas = [ReflectedReaders,ReflectedColumns].map { |klass| klass.new(table,late,models,pins) }
    end

    # A signature still needs a type contract. A declaration of a column
    # cannot exclude custom casts, an unsaved value, or a replaced reader.
    def shared_result(owner,eigen,call)
      return if eigen || call.arguments || call.block || call.attribute_write? || !@schemas
      token = "external:" + JSON.generate([["::#{owner}",false,call.name.to_s],nil])
      types = @schemas.lazy.map { |reader| reader.result(token) }.find(&:itself)
      return unless types
      @reader_checks[token] = types
      return unless @known.key?(token)
      fetch_types(token)
    end

    def receiver_values(node)
      return yielded_types(node) if @yield_sources.key?(node)
      return super unless Prism::LocalVariableReadNode === node
      throw :unknown unless @key && defs.fetch(@key,[]).one?
      flow = @slices[@key] ||= ExitSlice.analyze(defs.fetch(@key).first)
      throw :unknown unless flow
      leaves = flow.values[node]
      throw :unknown unless leaves && !leaves.empty?
      @needs.merge(%i[binding_identity no_hidden_write ordinary_control])
      leaves.reduce(Set.new) do |out,v|
        incoming = case v
                   when :nil then Set["nil"]
                   when :unknown then throw :unknown
                   when ExitSlice::Param then fetch_types(parameter_id(@key,v.name))
                   when Prism::ArrayNode then Set["::Array"]
                   when Prism::HashNode then Set["::Hash"]
                   else
                     throw :unknown if v.equal?(node)
                     evaluate(v)
                   end
        out | incoming
      end
    end

    def apply_origins(model,original,sites,expressions)
      # Expand the intermediate nodes too, without turning interface
      # declarations, void or excluded product rows into seeds or targets.
      expanded = model.dup
      expanded.instance_variable_set(:@targets,model.slots - model.seeds.keys - model.missing)
      solved = apply_slices(expanded,expressions)
      solved.instance_variable_set(:@targets,model.targets.dup)
      solved.instance_variable_set(:@prices,model.prices.dup)
      solved.instance_variable_set(:@requirements,nil)
      @receiver_bounds,@barriers,@proofs_used,@growth = {},{},{},[]
      pending = (model.slots - model.seeds.keys - model.missing).select do |id|
        stops = solved.graph.rows.fetch(id,[]).filter_map(&:stop)
        next false if stops.empty? || !(stops - ProductOpportunities::GROUPS[:call_chains]).empty?
        sites.fetch(id,[]).none? { |s| s && s.first.first&.start_with?("external:") }
      end.to_set
      loop do
        @reviews = solved.prices.select { |_,v| v == :review }.keys.to_set
        @final_flow = OriginFlow.new(solved)
        @known = @final_flow.known
        batch = pending.filter_map do |id|
          edges = rewrite(id,original.rows.fetch(id,[]),sites[id])
          [id,edges] if edges
        end.to_h
        break if batch.empty?
        batch.each_value do |es|
          es.each do |edge|
            next unless edge.kind == :gate && edge.source.start_with?("dispatch:")
            solved.prices[edge.source] = :review
            solved.graph.add(edge.source,:review,stop: :outside) unless solved.graph.rows.key?(edge.source)
          end
        end
        @growth << [batch.size,(batch.keys & model.targets.to_a).size]
        pending.subtract(batch.keys)
        solved.graph.rows.merge!(batch)
      end
      solved
    end
  end
end

module Chain
  class ProductOrigins
    def self.four(inputs)
      rows = ProductRun.graphs(inputs)
      paths = []
      models = inputs.each_with_index.map do |(root,project,dir,gems,product,_),i|
        inv = inventory(product)
        audit = LateNames.new
        audit.inventory(dir,gems)
        table = JSON.parse(File.read(File.join(dir,"out/table.json")))
        lines = NominalCalls.locations(root)
        pins = FixedContracts.load(root,gems)
        callers = ProductCallers.read(root).verify(table,audit.named,lines,rbs: pins)
        row = callers.apply(rows.fetch(i),inv)
        sites = ProductSites.collect_positions(root,project)
        paths << sites
        scan = new(table,audit.named).setup(Prism.parse(Input.read(root)).value,lines,pins)
        prior = ProductSlices.new(table,audit.named).setup(Prism.parse(Input.read(root)).value,lines,pins)
        earlier = prior.apply_paths(row,inv,sites)
        expressions = ExpressionSites.collect_sites(root,project)
        sliced = prior.apply_slices(earlier,expressions)
        facts = JSON.parse(File.read(File.join(product,".sigfactory/facts.json")))
        scan.readers(table,audit.named,facts.fetch("models"),pins)
        result = scan.apply_origins(sliced,row.first,sites,expressions)
        p batches: scan.growth, readers: scan.reader_checks.size,
          stops: scan.barriers.slice(*result.targets).values.tally
        yield i,scan,sliced,result,sites,row.first,expressions,table,audit.named,lines,pins if block_given?
        result
      end
      raise "population drift" unless models.sum { |m| m.slots.size } == 3934
      p ProductBaseline.summary(models)
      p ProductOpportunities.next_bounds(models,paths)
      models
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  Chain::ProductOrigins.four(ARGV.each_slice(6).to_a)
end
