# frozen_string_literal: true

require_relative "product_expression"

module Chain
  class BranchSlice < ExitSlice
    attr_reader :truths
    # Preflight with the full walk before choosing arms. Each replay sees
    # a subset of exits. A skipped or failed replay invalidates the family.
    def self.paths(body,limit: 128)
      return unless ExitSlice.analyze(body)
      pending = [[]]
      complete = []
      until pending.empty?
        prefix = pending.pop
        split = catch(:split) do
          result = catch(:unstructured) { new(body,prefix) }
          return unless result
          complete << result
          nil
        end
        split&.times { |i| pending << (prefix + [i]) }
        return if complete.size + pending.size > limit
      end
      complete
    end

    def initialize(body,prefix)
      @prefix = prefix.dup
      @truths = {}
      super(body)
    end

    def check_exits(_body)
      throw :unstructured unless @prefix.empty?
    end

    def choose(count)
      @prefix.shift || throw(:split,count)
    end

    def truth(set)
      if set.one?
        value = set.first
        return false if value == :nil || Prism::NilNode === value || Prism::FalseNode === value
        return true if [Prism::TrueNode,Prism::StringNode,Prism::IntegerNode,Prism::SymbolNode,
          Prism::ArrayNode,Prism::HashNode].any? { |kind| kind === value }
        # The same incoming formal or the same expression evaluated once
        # has stable Ruby truthiness. Unrelated unknowns never share a key.
        return @truths.fetch(value) { @truths[value] = choose(2).zero? } unless value == :unknown
      end
      choose(2).zero?
    end

    def walk(node,env)
      case node
      when Prism::IfNode,Prism::UnlessNode
        state,test = flow(node.predicate,env)
        return [nil,Set.new] unless state
        yes = truth(test)
        yes = !yes if Prism::UnlessNode === node
        other = Prism::IfNode === node ? node.subsequent : node.else_clause
        flow(yes ? node.statements : other,state)
      when Prism::AndNode,Prism::OrNode
        state,left = flow(node.left,env)
        return [nil,Set.new] unless state
        truth(left) == (Prism::AndNode === node) ? flow(node.right,state) : [state,left]
      when Prism::LocalVariableAndWriteNode,Prism::LocalVariableOrWriteNode
        throw :unstructured if @captured_writes.include?(node.name)
        left = env.fetch(node.name,Set[:nil])
        return [env,left] unless truth(left) == (Prism::LocalVariableAndWriteNode === node)
        state,value = flow(node.value,env)
        [state&.merge(node.name=>value),value]
      when Prism::CaseNode
        state = node.predicate ? flow(node.predicate,env).first : env
        arm = node.conditions[choose(node.conditions.size+1)]
        flow(arm ? arm.statements : node.else_clause,state)
      else super
      end
    end
  end

  class ProductPaths < ProductExpression
    Family = Data.define(:paths) do
      def values = self
      def [](node) = paths.map { |p| [p,p.values[node]] }
      def returns = paths.map { |p| [p,p.returns] }
    end

    def receiver_values(node)
      members = super
      return members unless Prism::LocalVariableReadNode === node
      flow = @slices[@key]
      return members unless BranchSlice === flow
      leaves = flow.values[node]
      return members unless leaves&.one? && flow.truths[leaves.first]
      # Only erase exact false and nil. A nominal superclass is not
      # evidence of truthiness and unknown arms already failed above.
      narrowed = members - %w[false nil ::FalseClass ::NilClass]
      narrowed = (narrowed - ["bool"]) | ["true"] if narrowed.include?("bool")
      throw :unknown if narrowed.empty?
      narrowed
    end

    def path_counts
      (@families || {}).values.map { |family| family.paths.size }.tally
    end

    def enter(key)
      super
      @families ||= {}
      @families[key] ||= Family.new(BranchSlice.paths(defs.fetch(key).first) || throw(:blocked,:limit))
    end

    def records(edge,alternatives)
      original = @slices.fetch(@key)
      live = alternatives.select { |_,values| values && !values.empty? }
      throw :blocked,:unreachable if live.empty?
      live.flat_map do |path,values|
        @slices[@key] = path
        super(edge.with(requires: edge.requires | [:branch_coverage]),values)
      end
    ensure
      @slices[@key] = original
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
    before << expressions.apply_external(bound,nil,{},index)
    pass = Chain::ProductPaths.new(table,late).setup(Prism.parse(Input.read(root)).value,lines,pins)
    pass.readers(table,late,facts.fetch("models"),pins)
    after << pass.apply_slices(before.last,index)
    p paths: pass.path_counts, batches: pass.changes.map(&:size), failed: pass.stops.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size
  p Chain::ProductCapacity.next_bounds(after)
end
