# frozen_string_literal: true

require_relative "product_inline"

module Chain
  module LexicalDeclarations
    # Only direct lexical declarations. An eval or an arbitrary block
    # may bind a method to an unrelated owner.
    def declarations(node,owner="",singleton=false,out=[])
      case node
      when Prism::ProgramNode, Prism::StatementsNode
        node.compact_child_nodes.each { |child| declarations(child,owner,singleton,out) }
      when Prism::ClassNode, Prism::ModuleNode
        path = node.constant_path.slice
        if !singleton && path.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
          return out if !owner.empty? && path.include?("::") && !path.start_with?("::")
          name = path.start_with?("::") ? path : "#{owner}::#{path}"
          declarations(node.body,name,false,out)
        end
      when Prism::SingletonClassNode
        declarations(node.body,owner,true,out) if !singleton && Prism::SelfNode === node.expression
      when Prism::DefNode
        return out if owner.empty? || (node.receiver && (singleton || !(Prism::SelfNode === node.receiver)))
        out << [[owner,singleton || !!node.receiver,node.name.to_s],node]
      end
      out
    end
  end

  class ProductGemBodies < ProductInline
    include LexicalDeclarations
    attr_reader :matched, :attempts

    def apply_gems(*args)
      @files = {}
      @gem_keys = {}
      @matched = Set.new
      @attempts = Set.new
      apply_inline(*args)
    end

    def priced(id)
      @gem_used = false
      result = super
      result if @gem_used || !result.is_a?(Array)
    end

    def result_for(entry,call,type)
      normal = super
      return normal if normal
      owner,eigen,info = entry
      return unless @rbs && Array === info && info[2] == call.name.to_s &&
        info.first.to_s.start_with?("/runbox/gems/")
      @attempts << @current
      pin = @rbs.pinned_source(info.first)
      return unless Array === pin
      file = pin.last
      rows = @files[file] ||= begin
        tree = Prism.parse_file(file)
        tree.success? ? declarations(tree.value) : []
      end
      key = ["::#{owner}",eigen,info[2]]
      hits = rows.select { |k,node| k == key && node.location.start_line == info[1] }
      return unless hits.one?
      body = hits.first.last
      return if defs.key?(key) && !@gem_keys.key?(key)
      return if @gem_keys.key?(key) && @gem_keys[key] != info
      @matched << @current
      throw :stop,:binding unless Hash === nominal_bindings(body.parameters,call)
      @gem_keys[key] = info
      defs[key] = [body]
      @gem_used = true
      @needs << :pinned_gem_body
      [:source,nil]
    rescue SystemCallError
      nil
    end

    def value(leaf,key,host,flow)
      if @gem_keys.key?(key) && (Prism::InstanceVariableReadNode === leaf ||
          Prism::ConstantReadNode === leaf || Prism::ConstantPathNode === leaf)
        throw :stop,:gem_scope
      end
      super
    end

    def dispatch_position(call,key)
      @gem_keys.key?(key) ? [key,*super] : super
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
    after << gems.apply_gems(before.last,original,paths,index,candidates[:gem_body])
    p attempted: gems.attempts.size, matched: gems.matched.size,
      stages: gems.matched.map { |id| gems.screen[id] }.tally
    trials[-1] = {inputs: after.last.targets.grep(/^p:/).to_set,
      outputs: after.last.targets.grep(/^[mv]:/).to_set}
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p Chain::ProductShapes.next_bounds(after,trials,kinds: %i[inputs outputs])
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    gems: witness[1].values.count { |proof| proof.assumptions.include?(:pinned_gem_body) }
end
