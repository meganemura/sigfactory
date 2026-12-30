# frozen_string_literal: true

require_relative "product_union"

module Chain
  class ProductShapes < ProductUnion
    STOPS = (ProductOpportunities::GROUPS.fetch(:expression_flow) + [:unknown_value]).freeze

    def cohorts
      groups = {blocks: Set.new,fields: Set.new}
      defs.each do |key,bodies|
        bodies.each do |body|
          nodes = ResponseRoute.nodes(body)
          ids = [method_id(key)]
          unless key[1]
            nodes.each do |node|
              ids << field(key,node.name) if node.type.to_s.match?(/instance_variable_.*(write|target)/)
            end
          end
          groups[:blocks].merge(ids) if nodes.any? { |n| %i[block_node yield_node].include?(n.type) }
          groups[:fields].merge(ids) if nodes.any? { |n| Prism::InstanceVariableReadNode === n }
        end
      end
      groups
    end

    # Optimistically replace all blockers by a single coverage review
    # for each targeted output. Keep these models out of the replay.
    def self.next_bounds(models,groups,kinds: %i[blocks fields])
      kinds.to_h do |kind|
        count = 0
        trials = models.map.with_index do |model,i|
          graph = Graph.new
          graph.rows.merge!(model.graph.rows)
          prices = model.prices.dup
          model.targets.each do |id|
            next unless groups.fetch(i).fetch(kind).include?(id) && !model.missing.include?(id)
            next unless model.requirements.fetch(id).empty? && graph.rows.fetch(id,[]).any?(&:stop)
            count += 1
            graph.rows[id] = []
            graph.add(id,:capacity,literal: :optimistic)
            token = "review:capacity:" + id
            prices[token] = :review
            graph.add(id,:gate,source: token)
            graph.add(token,:review,stop: :outside)
          end
          copy = model.dup
          copy.instance_variable_set(:@graph,graph)
          copy.instance_variable_set(:@prices,prices)
          copy.instance_variable_set(:@requirements,nil)
          copy
        end
        [kind,ProductCapacity.report(trials).merge(rows: count)]
      end
    end

    def apply_shapes(model,original,extra)
      prepare_actuals(extra)
      @sites = @calls.values + extra.map(&:node)
      @groups = {}
      @parents = {}.compare_by_identity
      defs.values.flatten.each do |body|
        ResponseRoute.nodes(body).each { |n| n.compact_child_nodes.each { |child| @parents[child] = n } }
      end
      targets = model.targets.reject { |id| model.missing.include?(id) }.select do |id|
        stops = model.graph.rows.fetch(id,[]).filter_map(&:stop)
        !stops.empty? && (stops - STOPS).empty?
      end
      apply_hints(model,original,targets.to_h { |id| [id,true] },[])
    end

    def composite?(node)
      Prism::ArrayNode === node || Prism::HashNode === node
    end

    # A local carrying a fresh aggregate may only have one consumer.
    # Follow assignments through the reaching-value map, including aliases.
    def isolated!(node,flow)
      body = defs.fetch(@key).first
      nodes = ResponseRoute.nodes(body)
      throw :blocked,:escape if nodes.any? { |n| %i[ensure_node block_node lambda_node].include?(n.type) }
      throw :blocked,:escape if nodes.any? { |n| Prism::MultiWriteNode === n }
      flow.values.each do |expr,values|
        next unless values.include?(node) && expr.type.to_s.match?(/write_node$/)
        throw :blocked,:escape unless Prism::LocalVariableWriteNode === expr && @parents[expr].equal?(body.body)
        uses = nodes.count { |n| Prism::LocalVariableReadNode === n && n.name == expr.name }
        throw :blocked,:escape unless uses <= 1
      end
    end

    def component(node,flow)
      node = node.value if Prism::ImplicitNode === node
      leaves = flow.values[node]
      throw :blocked,:unknown unless leaves && !leaves.empty?
      types = leaves.flat_map do |leaf|
        if composite?(leaf)
          [shape(leaf,flow)]
        elsif Prism::CallNode === leaf
          throw :blocked,:component if leaf.attribute_write? || leaf.block
          values = catch(:unknown) { evaluate(leaf) }
          throw :blocked,:component unless values && !values.empty? && values.all? { |v| Graph.exact?(v) }
          ResponseRoute.nodes(leaf).grep(Prism::CallNode).each do |call|
            @shape_calls << [call.location.start_offset,call.location.end_offset]
          end
          values.to_a
        elsif ExitSlice::Param === leaf
          values = catch(:unknown) { fetch_types(parameter_id(@key,leaf.name)) }
          throw :blocked,:component unless values && values.all? { |v| Graph.exact?(v) }
          values.to_a
        elsif leaf == :nil
          ["nil"]
        elsif Prism::Node === leaf && ProductCallers::TYPES.key?(leaf.type)
          [ProductCallers::TYPES.fetch(leaf.type)]
        else
          throw :blocked,:component
        end
      end
      types.uniq.sort
    end

    def shape(node,flow)
      isolated!(node,flow)
      elements = node.elements
      throw :blocked,:empty if elements.empty?
      if Prism::ArrayNode === node
        throw :blocked,:splat if elements.any? { |n| Prism::SplatNode === n }
        values = elements.flat_map { |n| component(n,flow) }.uniq.sort
        "::Array[#{values.join(' | ')}]"
      else
        throw :blocked,:splat unless elements.all? { |n| Prism::AssocNode === n }
        keys = elements.flat_map { |n| component(n.key,flow) }.uniq.sort
        values = elements.flat_map { |n| component(n.value,flow) }.uniq.sort
        "::Hash[#{keys.join(' | ')}, #{values.join(' | ')}]"
      end
    end

    def records(edge,leaves)
      throw :blocked,:unreachable unless leaves && !leaves.empty?
      leaves.flat_map do |leaf|
        unless composite?(leaf)
          next super(edge,Set[leaf])
        end
        throw :blocked,:escape if edge.kind == :write
        @dependencies,@signatures = Set.new,[]
        @needs = Set[:fresh_composite,:binding_identity,:no_hidden_write,:exit_coverage]
        value = shape(leaf,@slices.fetch(@key))
        RBS::Parser.parse_type(value,require_eof: true)
        rows = @dependencies.map { |id| Edge.new(:receiver_evidence,id,nil,nil,[],nil) }
        rows << Edge.new(edge.kind,nil,value,nil,edge.requires | @needs.to_a,nil)
      end
    end

    def replacement(id,edges,index)
      @shape_calls = Set.new
      result = id.start_with?("p:") ? super : body_result(id,edges)
      @shape_calls.each do |position|
        token = "dispatch:" + JSON.generate([id,"component",position])
        result << Edge.new(:gate,token,nil,nil,[],nil)
      end
      result
    end

    def body_result(id,edges)
      gates = (@original.rows.fetch(id,[]) + edges).select { |e| e.kind == :gate }.uniq
      throw :blocked,:fee unless gates.all? { |e| @reviews.include?(e.source) }
      if id.start_with?("m:")
        key = @methods[id] || throw(:blocked,:definition)
        exits = [[key,enter(key).returns]]
        edge = Edge.new(:return,nil,nil,nil,%i[body_identity lexical_self],nil)
      else
        stores = @stores.fetch(id,[])
        throw :blocked,:store if stores.empty?
        exits = stores.map do |key,write|
          throw :blocked,:store if @dynamic.include?(key.first) || @writers.include?(write.name.to_s.delete_prefix("@"))
          throw :blocked,:store unless Prism::InstanceVariableWriteNode === write || Prism::InstanceVariableOrWriteNode === write
          [key,enter(key).values[write.value]]
        end
        edge = Edge.new(:write,nil,nil,nil,%i[all_stores field_identity lexical_self],nil)
        gates << edge.with(literal: "nil",requires: [:before_first_write])
      end
      exits.each_with_index do |(key,leaves),i|
        enter(key)
        gates.concat(records(edge,leaves))
        leaves.select { |v| Prism::CallNode === v || Prism::SuperNode === v || Prism::ForwardingSuperNode === v }.each_with_index do |_,j|
          gates << Edge.new(:gate,"dispatch:" + JSON.generate([id,"shape",i,j]),nil,nil,[],nil)
        end
      end
      gates.uniq
    end
  end
end
if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before,after,groups = [],[],[]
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
    after << shapes.apply_shapes(before.last,original,extra)
    p batches: shapes.batches, failures: shapes.failures.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,groups)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    shapes: witness[1].values.count { |proof| proof.assumptions.include?(:fresh_composite) }
end
