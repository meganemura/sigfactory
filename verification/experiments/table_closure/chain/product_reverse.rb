# frozen_string_literal: true

require_relative "product_paths"

module Chain
  class ProductReverse < ProductPaths
    DIRECT = %i[complex_call receiver external_call external_constructor].freeze
    attr_reader :screen

    def candidates(model,_paths)
      @screen = {}
      @index = Hash.new { |h,k| h[k] = Set.new }
      @modules.each do |owner,info|
        %w[methods own].each do |kind|
          (info[kind] || {}).each do |label,entry|
            next unless entry == 0 || (Array === entry && entry[2] == label)
            next if @late.include?([owner,label])
            @index[label] << [owner,kind == "own",entry]
          end
        end
      end
      model.targets.filter_map do |id|
        next if model.missing.include?(id)
        stops = model.graph.rows.fetch(id,[]).filter_map(&:stop)
        next if stops.empty? || !(stops - DIRECT - [:call_result]).empty?
        [id,stops.include?(:call_result) ? :chain : :direct]
      end.to_h
    end

    def result_for(entry,call,type)
      owner,eigen,info = entry
      name = call.name.to_s
      args,keywords = contract_arguments(call)
      return unless args
      actual = args.map { |a| LITERALS[a.type] }
      if info == 0
        return unless @rbs
        result = @rbs.resolve(owner,eigen,name,args.size,actual,keywords: keywords,
          block: !!call.block,receiver: type)
      elsif info.first.to_s.start_with?("/runbox/app/")
        dest = ["::#{owner}",eigen,name]
        body = defs.fetch(dest,[])
        return unless body.one? && @available.include?(method_id(dest))
        line = body.first.location.start_line
        _,file,start = @locations.find { |limit,*| limit >= line }
        return unless file && info.take(2) == ["/runbox/app#{file}",line-start]
        return unless Hash === nominal_bindings(body.first.parameters,call.copy(block: nil))
        return [:source,method_id(dest)]
      elsif @rbs && !call.block && info.first.to_s.start_with?("/runbox/gems/")
        result = @rbs.gem_contract(info.first,owner,eigen,name,actual: actual,
          receiver: type,keywords: keywords)
      end
      return unless Array === result && Set === result.first && !result.first.empty?
      return unless result.first.all? { |v| Graph.exact?(v) }
      [:rbs,*result]
    rescue RBS::BaseError
      nil
    end

    def reverse(call,key,id)
      @screen[id] = :syntax
      return unless Prism::CallNode === call && defs.fetch(key,[]).one?
      return if call.attribute_write? || %i[send __send__ public_send eval method_missing initialize].include?(call.name)
      if call.block
        return unless Prism::BlockNode === call.block
        return if ResponseRoute.nodes(call.block).any? { |n| %i[break_node return_node redo_node retry_node].include?(n.type) }
      end
      entries = @index.fetch(call.name.to_s,[])
      @screen[id] = :no_definition
      return if entries.empty?
      @screen[id] = :scope
      return unless catch(:blocked) { enter(key); true } == true
      @needs = Set[:fixed_definitions,:reviewed_dispatch,:receiver_ancestry,:binding_identity,:no_hidden_write]
      @dependencies = Set.new
      @signatures = []
      @screen[id] = :receiver
      recv = call.receiver
      types = catch(:unknown) do
        if !recv || Prism::SelfNode === recv
          throw :unknown unless @modules.dig(key.first.delete_prefix("::"),"class")
          Set[key[1] ? "singleton(#{key.first})" : key.first]
        elsif Prism::ConstantReadNode === recv || Prism::ConstantPathNode === recv
          Set[seed(recv,key,receiver: true) || throw(:unknown)]
        else
          receiver_values(recv)
        end
      end
      return unless types && !types.empty?
      types = (types - ["bool"]) | ["true","false"] if types.include?("bool")
      values,links = Set.new,Set.new
      types.each do |type|
        if type == "nil" && call.safe_navigation?
          values << "nil"
          next
        end
        eigen = type.start_with?("singleton(")
        name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
        name = {"nil"=>"NilClass","true"=>"TrueClass","false"=>"FalseClass"}.fetch(name,name)
        @screen[id] = :lookup
        return unless @modules.dig(name,"class")
        fixed_constant = eigen && (Prism::ConstantReadNode === recv || Prism::ConstantPathNode === recv)
        owners = fixed_constant ? [name] : (@descendants[name] | [name])
        owners.map { |c| lookup(c,eigen,call.name.to_s) }.uniq.each do |entry|
          return unless entries.include?(entry)
          @screen[id] = :contract
          result = result_for(entry,call,type)
          return unless result
          if result.first == :source
            links << result[1]
            @needs << :body_identity
          else
            values.merge(result[1])
            @signatures |= result[2]
            @needs << :rbs
          end
        end
      end
      @screen[id] = :verified
      [values,@dependencies,@needs,@signatures,links]
    end

    def path(site,id,_index)
      request,key,_,positions = site
      calls = positions.map { |pos| @calls[pos] }
      return unless !calls.empty? && calls.all? && calls.map { |c| c.name.to_s } == request.last
      reverse(calls.last,key,id)
    end

    def rewrite(id,edges,sites)
      result = super
      return unless result
      # Preserve all occurrence charges, including intermediate sends.
      result + edges.select { |e| e.kind == :gate }
    end

    def replacement(id,edges,index)
      return :alignment unless index && edges.select(&:stop) == index.map(&:first)
      kept = edges.reject(&:stop)
      index.each_with_index do |(edge,site),i|
        return :alignment unless site
        key,type,a,b = site
        answer = reverse(@roots[[[a,b],type]],key,id)
        return @screen[id] unless answer
        values,deps,needs,used,links = answer
        @proofs_used[id] = (@proofs_used[id] || []) | used
        req = edge.requires | needs.to_a
        token = "dispatch:" + JSON.generate([id,"outer",i])
        kept << Edge.new(:gate,token,nil,nil,[],nil)
        deps.each { |dep| kept << Edge.new(:receiver_evidence,dep,nil,nil,[],nil) }
        links.each { |link| kept << Edge.new(edge.kind,link,nil,nil,req,nil) }
        values.each { |v| kept << Edge.new(edge.kind,nil,v,nil,req,nil) }
      end
      kept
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
    bound = binder.bind(external)
    expressions = Chain::ProductExpression.new(table,late).setup(Prism.parse(Input.read(root)).value,lines,pins)
    facts = JSON.parse(File.read(File.join(product,".sigfactory/facts.json")))
    expressions.readers(table,late,facts.fetch("models"),pins)
    previous = expressions.apply_external(bound,nil,{},index)
    pass = Chain::ProductPaths.new(table,late).setup(Prism.parse(Input.read(root)).value,lines,pins)
    pass.readers(table,late,facts.fetch("models"),pins)
    before << pass.apply_slices(previous,index)
    rev = Chain::ProductReverse.new(table,late).setup(Prism.parse(Input.read(root)).value,lines,pins)
    rev.readers(table,late,facts.fetch("models"),pins)
    after << rev.apply_external(before.last,original,paths,index)
    p results: rev.screen.values.tally, failed: rev.failures.size
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size
  p Chain::ProductCapacity.next_bounds(after)
end
