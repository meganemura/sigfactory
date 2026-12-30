# frozen_string_literal: true

require_relative "product_prefix"

module Chain
  class ProductOutside < ProductHosts
    include LexicalDeclarations
    attr_reader :checks, :hits, :accepted

    def declarations(node,owner="",singleton=false,out=[])
      if Prism::CallNode === node && !node.receiver && !node.block &&
          %i[public private protected].include?(node.name) && node.arguments&.arguments&.one? &&
          Prism::DefNode === node.arguments.arguments.first
        return super(node.arguments.arguments.first,owner,singleton,out)
      end
      super
    end

    def setup(tree,lines,rbs)
      super
      @lexical = declarations(tree).group_by(&:first)
      @files = {}
      self
    end

    def definition(key)
      owner = key.first.delete_prefix("::")
      return :absent unless @modules.key?(owner)
      return :late if @late.include?([owner,key.last])
      info = @modules.dig(owner,key[1] ? "own" : "methods",key.last)
      return :missing unless Array === info && info[2] == key.last
      path,line = info
      if path.to_s.start_with?("/runbox/app/lib/","/runbox/app/config/")
        return :unreadable unless @root && path.end_with?(".rb")
        file = File.join(@root,path.delete_prefix("/runbox/app/"))
        return :unreadable unless File.file?(file) && File.realpath(file) == file
        bodies = @files[path] ||= begin
          parsed = Prism.parse_file(file)
          parsed.success? ? declarations(parsed.value).group_by(&:first) : {}
        end
        rows = bodies.fetch(key,[])
        return :lexical unless rows.one?
        body = rows.first.last
        return :location unless body.location.start_line == line
      elsif path.to_s.start_with?("/runbox/app/app/")
        if !key[1] && @reader_fields.key?([owner,key.last])
          return [info,:reader]
        end
        rows = @lexical.fetch(key,[])
        return :lexical unless rows.one?
        body = rows.first.last
        n = body.location.start_line
        _,file,start = @locations.find { |limit,*| limit >= n }
        return :location unless file && [path,line] == ["/runbox/app#{file}",n-start]
      elsif path.to_s.start_with?("/runbox/gems/") && @rbs
        pin = @rbs.pinned_source(path)
        return :pin unless Array === pin
        bodies = @files[path] ||= begin
          parsed = Prism.parse_file(pin.last)
          parsed.success? ? declarations(parsed.value).group_by(&:first) : {}
        end
        rows = bodies.fetch(key,[])
        return :lexical unless rows.one?
        body = rows.first.last
        return :location unless body.location.start_line == line
      else
        return :location
      end
      [info,body]
    rescue SystemCallError
      :unreadable
    end

    def apply_outside(model,original,paths,index,inventory,root: nil)
      @root = root && File.realpath(root)
      @outside,@checks,@hits,@accepted = {},{},Set.new,Set.new
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      seeds = model.seeds.dup
      inventory.each do |id,row|
        next if model.slots.include?(id) || ProductBaseline.category(row) != :product
        match = /\Am:(::[A-Z]\w*(?:::[A-Z]\w*)*)([.#])(.+)\z/.match(id)
        unless match
          @checks[id] = if id.match?(/::_View[.#]/)
                          :view
                        elsif id.start_with?("m:")
                          :owner
                        else
                          :input
                        end
          next
        end
        key = [match[1],match[2] == ".",match[3]]
        found = definition(key)
        if Symbol === found
          @checks[id] = found
          next
        end
        info,body = found
        token = "outside:" + id
        raise "duplicate premise" if graph.rows.key?(token) || seeds.key?(token)
        @checks[id] = body == :reader ? :reader : :body
        @outside[key] = [info,body,token]
        seeds[token] = row.fetch(1)
        graph.add(token,:product,literal: seeds[token],requires: %i[product outside_return fixed_definitions])
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@seeds,seeds)
      copy.instance_variable_set(:@requirements,nil)
      apply_hosts(copy,original,paths,index,model.targets)
    end

    def priced(id)
      @current = id
      @matched = false
      result = super
      return result unless Array === result
      return unless @matched
      @accepted << id
      result
    end

    def result_for(entry,call,type)
      owner,eigen,info = entry
      key = ["::#{owner}",eigen,call.name.to_s]
      return super unless @outside.key?(key)
      expected,body,token = @outside.fetch(key)
      throw :stop,:identity unless info == expected
      if body == :reader
        throw :stop,:binding if call.arguments
        @needs << :standard_reader_at_load
      else
        throw :stop,:binding unless Hash === nominal_bindings(body.parameters,call)
      end
      @hits << @current
      @matched = @used = true
      @needs.merge(%i[outside_return body_identity])
      [:source,token]
    end
  end
end

module Chain
  class OutsideScreens < ProductFields
    def argument_groups(model,paths,index)
      groups = {arguments: Set.new, receiver: Set.new}
      each_dispatch(model,paths,index) do |id,calls|
        groups[:arguments] << id if calls.any?(&:arguments)
        groups[:receiver] << id if calls.any? { |c| Prism::LocalVariableReadNode === c.receiver }
      end
      groups
    end
    def screens(model,paths,index,checks)
      names = {verified: Set.new, views: Set.new, outside: Set.new}
      checks.each do |id,status|
        next unless id.start_with?("m:")
        name = id.split(/[.#]/).last
        names[:outside] << name
        names[:verified] << name if %i[body reader].include?(status)
        names[:views] << name if status == :view
      end
      groups = names.transform_values { Set.new }
      each_dispatch(model,paths,index) do |id,calls|
        names.each do |kind,possible|
          groups[kind] << id if calls.any? { |call| possible.include?(call.name.to_s) }
        end
      end
      groups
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
    after << outside.apply_outside(before.last,original,paths,index,inventory(product),root: root)
    trials[-1] = build.call(Chain::OutsideScreens).screens(after.last,paths,index,outside.checks)
    trials[-1].merge!(build.call(Chain::OutsideScreens).argument_groups(after.last,paths,index))
    p checks: outside.checks.values.tally, hits: outside.hits.size, complete: outside.accepted.size
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[verified views outside arguments receiver])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    outside: witness[1].values.count { |proof| proof.assumptions.include?(:outside_return) }
end
