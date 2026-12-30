# frozen_string_literal: true

require_relative "product_generic"

module Chain
  class ProductDiagnostics < ProductGeneric
    attr_reader :matched, :library, :added

    def candidates(_model,_paths)
      @hints.transform_values { :direct }
    end

    def apply_diagnostics(model,original,product)
      data = Slots.without_db(JSON.parse(File.read(File.join(product,".sigfactory/results.json"))),product)
      rows = Slots.slots(data).to_h { |s| [Slots.id(s),s.reason] }
      hints = DiagnosticCapacity.index(model,product).select { |_,v| v == :named }
      apply_hints(model,original,rows.slice(*hints.keys),data.fetch("library",[]))
    end

    def apply_hints(model,original,hints,library)
      @hints,@original,@matched = hints,original,{}
      @methods = defs.keys.to_h { |k| [method_id(k),k] }
      @stores = Hash.new { |h,k| h[k] = [] }
      defs.each do |key,bodies|
        next if key[1]
        bodies.each do |body|
          ResponseRoute.nodes(body).each do |node|
            next unless node.type.to_s.match?(/\Ainstance_variable_.*(write|target)_node\z/)
            @stores[field(key,node.name)] << [key,node]
          end
        end
      end
      copy = model.dup
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      seeds = model.seeds.dup
      @library = {}
      library.group_by { |r| [r.fetch("owner").delete_prefix("::"),r["singleton"],r["name"]] }.each do |key,group|
        next unless group.one?
        t = group.first["type"]
        next unless ProductBaseline.category([:typed,t]) == :product && !Sigfactory::InterfaceOnly.in?(t)
        id = "library:" + JSON.generate(key)
        graph.add(id,:product,literal: t,requires: %i[product product_library])
        seeds[id] = t
        @library[key] = id
      end
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@seeds,seeds)
      copy.instance_variable_set(:@requirements,nil)
      @existing = graph.rows.keys.to_set
      after = apply_external(copy,original,{},{})
      @added = after.graph.rows.values.flatten(1).filter_map(&:source).grep(/^external:/).to_set & (@external - @existing)
      @added.each do |id|
        after.prices[id] = :external
        after.graph.add(id,:contract,stop: :outside)
      end
      after
    end

    def dispatch(type,call)
      if @library && !call.block && !call.attribute_write? && contract_arguments(call)
        owner,eigen,info = stable_entry(type.split("[",2).first,call)
        id = @library[[owner,eigen,call.name.to_s]]
        if id && Array === info && info[2] == call.name.to_s && info.first.to_s.start_with?("/runbox/gems/") &&
            @rbs && Array === @rbs.pinned_source(info.first)
          @needs.merge(%i[fixed_definitions body_identity product_library])
          return fetch_types(id)
        end
      end
      super
    end

    # Keep the existing external price unit (one universal normal return
    # contract per pinned owner, side and name). Never charge a diagnostic
    # expression itself as though paying it proved its enclosing result.
    def terminal(type,call)
      established = super
      return established if established || !call.equal?(@endpoint)
      owner,eigen,info = stable_entry(type,call)
      return unless Array === info && info[2] == call.name.to_s
      return unless info.first.to_s.start_with?("/runbox/gems/") && @rbs
      return unless Array === @rbs.pinned_source(info.first) && contract_arguments(call)
      return if @library.key?([owner,eigen,info[2]])
      token = "external:" + JSON.generate([["::#{owner}",eigen,info[2]],nil])
      return if @existing.include?(token)
      @external << token
      @needs << :external_coverage
      token
    end

    def position(node)
      line = node.location.start_line
      _,file,start = @locations.find { |limit,*| limit >= line }
      [file&.delete_prefix("/"),line-start] if file
    end

    def trace(leaf,flow)
      return [] unless Prism::Node === leaf
      case leaf
      when Prism::CallNode
        [leaf] + trace(leaf.receiver,flow)
      when Prism::LocalVariableReadNode, Prism::ParenthesesNode
        [leaf] + flow.values.fetch(leaf,[]).flat_map { |v| v.equal?(leaf) ? [] : trace(v,flow) }
      else [leaf]
      end
    end

    def identify(reason,leaves,flow,write = nil)
      _,word = Slots.read(reason)
      nodes = leaves.flat_map { |v| trace(v,flow) }.uniq
      if write
        loc = reason.match(/written at (\S+):(\d+)/)
        return unless loc && position(write) == [loc[1].delete_prefix("./"),loc[2].to_i]
      else
        line = reason[/on line (\d+) is untyped/,1]
        return unless line
        nodes.select! { |v| position(v)&.last == line.to_i }
      end
      hits = nodes.select do |v|
        if reason.include?("because the result of")
          Prism::CallNode === v && v.name.to_s == word
        else
          v.slice.gsub(/\s*\n\s*(?=[.&])/,"").gsub(/\s*\n\s*/," ") == word
        end
      end
      hits.first if hits.one?
    end

    def replacement(id,edges,_index)
      reason = @hints.fetch(id)
      @matched.delete(id)
      exits = []
      if id.start_with?("m:")
        key = @methods[id] || throw(:blocked,:definition)
        flow = enter(key)
        loc = reason.match(/the def at (\S+):(\d+)/)
        throw :blocked,:location unless loc && position(defs.fetch(key).first) == [loc[1].delete_prefix("./"),loc[2].to_i]
        exits << [key,flow.returns,nil]
      else
        stores = @stores.fetch(id,[])
        throw :blocked,:missing_store if stores.empty?
        stores.each do |key,write|
          throw :blocked,:field if @dynamic.include?(key.first) || @writers.include?(write.name.to_s.delete_prefix("@"))
          throw :blocked,:store_shape unless Prism::InstanceVariableWriteNode === write || Prism::InstanceVariableOrWriteNode === write
          exits << [key,enter(key).values[write.value],write]
        end
      end
      hits = exits.filter_map do |key,leaves,write|
        throw :blocked,:unreachable unless leaves && !leaves.empty?
        identify(reason,leaves,enter(key),write)
      end
      throw :blocked,:no_unique_trace unless hits.one?
      @endpoint = hits.first
      @matched[id] = hits.first.type
      result = exits.flat_map do |key,leaves,write|
        enter(key)
        req = write ? %i[all_stores field_identity after_initialization] : [:body_identity]
        records(Edge.new(write ? :write : :return,nil,nil,nil,req | %i[reviewed_dispatch lexical_self],nil),leaves)
      end
      result << Edge.new(:write,nil,"nil",nil,[:before_first_write],nil) if id.start_with?("v:")
      fees = (@original.rows.fetch(id,[]) + edges).select { |e| e.kind == :gate }.uniq
      throw :blocked,:fee unless fees.all? { |e| @reviews.include?(e.source) }
      count = exits.sum { |_,leaves,_| leaves.grep(Prism::CallNode).size }
      [1,count].max.times do |j|
        fees << Edge.new(:gate,"dispatch:" + JSON.generate([id,"trace",j]),nil,nil,[],nil)
      end
      (result + fees).uniq
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  after = []
  before = Chain::ProductGeneric.four(inputs) do |i,model,original,tree,table,late,lines,pins,facts|
    scan = Chain::ProductDiagnostics.new(table,late).setup(tree,lines,pins)
    scan.readers(table,late,facts.fetch("models"),pins)
    after << scan.apply_diagnostics(model,original,inputs[i][4])
    p matched: scan.matched.size, added: scan.added.size, stops: scan.failures.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    library: witness[1].values.count { |proof| proof.assumptions.include?(:product_library) }
end
