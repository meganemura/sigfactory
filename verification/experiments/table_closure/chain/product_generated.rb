# frozen_string_literal: true

require_relative "product_actuals"

module Chain
  class ProductGenerated < ProductReverse
    attr_reader :contracts, :attempts

    def read_generated(product)
      @contracts = {}
      @attempts = Hash.new(0)
      files = Dir.glob(File.join(product,"sig/sigfactory/**/*.rbs"))
      raise "missing generated signatures" if files.empty?
      files.each do |file|
        RBS::Parser.parse_signature(File.read(file)).last.each do |decl|
          next unless decl.is_a?(RBS::AST::Declarations::Class) || decl.is_a?(RBS::AST::Declarations::Module)
          next unless decl.name.to_s.start_with?("::")
          owner = decl.name.to_s.delete_prefix("::")
          decl.members.each do |member|
            next unless RBS::AST::Members::MethodDefinition === member
            [false,true].each do |eigen|
              next unless eigen ? member.singleton? : member.instance?
              key = [owner,eigen,member.name.to_s]
              if @contracts.key?(key) || member.overloading? || !member.annotations.empty? ||
                  member.overloads.any? { |o| !o.annotations.empty? }
                @contracts[key] = nil
              else
                @contracts[key] = member.overloads.map(&:method_type)
              end
            end
          end
        end
      end
      self
    end

    def generated(entry,call)
      owner,eigen,info = entry
      key = [owner,eigen,call.name.to_s]
      @attempts[:lookup] += 1
      types = contracts[key]
      return unless types && !types.empty? && !call.block
      @attempts[:declared] += 1
      return unless Array === info && info[2] == key.last && info.first.to_s.start_with?("/runbox/gems/")
      return unless @rbs && Array === @rbs.pinned_source(info.first)
      @attempts[:pinned] += 1
      args,keywords = contract_arguments(call)
      return unless args && keywords.empty?
      actual = args.map { |arg| LITERALS[arg.type] }
      matches = @rbs.select(types,args.size,actual,intermediate: :signatures)
      return unless matches && matches.all? do |m|
        f = m.type
        m.type_params.empty? && f.required_positionals.map { |p| p.type.to_s } == actual &&
          f.trailing_positionals.empty? && ProductBaseline.category([:typed,m.to_s]) == :product
      end
      result = @rbs.select(matches,args.size,actual)
      return unless result
      @attempts[:verified] += 1
      values,used = result
      token = "generated:" + JSON.generate([key,used])
      @dependencies << token
      @needs.merge(%i[product generated_rbs rbs fixed_definitions])
      @generated[token] = values.to_a.sort.join(" | ")
      [values,used.map { |s| [*key,s] }]
    end

    def result_for(entry,call,type)
      normal = super
      return normal if normal
      value = generated(entry,call)
      [:rbs,*value] if value
    end

    # A direct expression has only its outer review. Path rewrites
    # already retain a separate gate for each occurrence.
    def replacement(id,edges,index)
      @inner = Set.new
      result = super
      return result unless Array === result
      @inner.each do |position|
        token = "dispatch:" + JSON.generate([id,"generated",position])
        result << Edge.new(:gate,token,nil,nil,[],nil)
      end
      result
    ensure
      @inner = nil
    end

    def dispatch(type,call)
      @inner << [call.location.start_offset,call.location.end_offset] if @inner
      entry = stable_entry(type,call)
      value = generated(entry,call)
      return super unless value
      @signatures |= value.last
      value.first
    end

    # New contract premises must be visible to OriginFlow before it
    # attempts a downstream receiver in the next pass.
    def apply_external(model,original,paths,index)
      loop do
        @generated = {}
        copy = super(model,original,paths,index)
        seeds = copy.seeds.dup
        @generated.each do |token,type|
          next if seeds.key?(token)
          seeds[token] = type
          copy.graph.add(token,:product,literal: type,requires: %i[product generated_rbs rbs fixed_definitions])
        end
        copy.instance_variable_set(:@seeds,seeds)
        return copy if batches.empty?
        model = copy
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  before,after = [],[]
  Chain::ProductGeneric.four(inputs) do |i,model,original,tree,table,late,lines,pins,facts,paths,index|
    build = lambda do |klass|
      scan = klass.new(table,late).setup(tree,lines,pins)
      scan.readers(table,late,facts.fetch("models"),pins)
      scan
    end
    root,_,_,_,product = inputs[i]
    previous = build.call(Chain::ProductDiagnostics).apply_diagnostics(model,original,product)
    before << build.call(Chain::ProductActuals).apply_actuals(previous,original,product,root)
    scan = build.call(Chain::ProductGenerated).read_generated(product)
    after << scan.apply_external(before.last,original,paths,index)
    p contracts: scan.contracts.size, attempts: scan.attempts, stops: scan.failures.size, screen: scan.screen.values.tally
  end
  old = Chain::ProductBaseline.measure(before)[1]
  witness = Chain::ProductBaseline.measure(after)
  p Chain::ProductBaseline.summary(after,witness: witness)
  p gained: (witness[1].keys-old.keys).size, lost: (old.keys-witness[1].keys).size,
    generated: witness[1].values.count { |proof| proof.assumptions.include?(:generated_rbs) }
end
