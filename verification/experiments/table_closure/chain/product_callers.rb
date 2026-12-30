# frozen_string_literal: true

require_relative "product_run"
require_relative "product_opportunities"
require_relative "entry_routes"

module Chain
  # Check a nested actual in isolation. No precomputed graph facts or
  # receiver placeholders are installed as values by this evaluator.
  class CallerExpression < NominalClosure
    def prepare(tree,lines,rbs)
      @locations = @reader_locations = lines
      @reader_fields = {}
      @rbs = rbs
      @iterating = true
      @facts = {}
      @container_returns = {}
      index_literal_writes(tree)
      index_scopes(tree)
      scan(tree)
      index_writes(tree)
    end

    def shared_result(*) = nil

    def constructor?(call,key,owner)
      return false unless call.name == :new && key.last == "initialize" && !key[1]
      return false unless seed(call,owner) == key.first
      _,_,info = lookup(key.first.delete_prefix("::"),false,"initialize")
      return false unless Array === info && info[2] == "initialize"
      line = defs.fetch(key).first.location.start_line
      _,file,start = @locations.find { |limit,*| limit >= line }
      file && info[0] == "/runbox/app#{file}" && info[1] == line-start
    end

    # Product nominal types are upper bounds. Reject any known overriding
    # body, including an unresolved or delayed definition on a subclass.
    def stable?(type,call,key)
      return false unless Graph.exact?(type) && type.start_with?("::")
      name = type.delete_prefix("::")
      return false unless @modules.dig(name,"class") && indexed_target(type,call,@locations)&.first == key
      @modules.all? do |candidate,info|
        next true unless info["class"] && info["objects"]&.include?(name)
        indexed_target("::#{candidate}",call,@locations)&.first == key
      end
    end

    def complete(expr,key)
      return unless @rbs
      @key = key
      @needs = Set.new
      @signatures = []
      @locals = {}
      @written = @rebound = Set.new
      types = catch(:unknown) { evaluate(expr) }
      return unless types && !types.empty? && types.all? { |t| Graph.exact?(t) }
      {computed: types, needs: @needs.to_a}
    end
  end

  # Conditional certificates only. A scan produces candidates and cannot
  # certify the absence of external, implicit, or reflective callers.
  class ProductCallers < Source
    attr_reader :outcomes, :auxiliary_sites
    Site = Data.define(:node,:view,:owner)
    TYPES = {string_node: "::String", interpolated_string_node: "::String", symbol_node: "::Symbol",
      integer_node: "::Integer", float_node: "::Float", true_node: "true", false_node: "false",
      nil_node: "nil", regular_expression_node: "::Regexp"}.freeze

    def index(tree,views = [],other = [])
      @tree = tree
      scan(tree)
      owners = {}.compare_by_identity
      defs.each do |key,ds|
        next unless ds.one?
        parts = ResponseRoute.nodes(ds.first)
        next if parts.any? { |p| p != ds.first && %i[class_node module_node def_node singleton_class_node block_node lambda_node].include?(p.type) }
        next if parts.grep(Prism::CallNode).any? { |c| %i[binding eval instance_eval class_eval module_eval].include?(c.name) }
        parts.grep(Prism::CallNode).each { |c| owners[c] = key }
      end
      @sites = ResponseRoute.nodes(tree).grep(Prism::CallNode).map { |c| Site.new(c,false,owners[c]) }
      @auxiliary_sites = views.map { |c| Site.new(c,true,nil) }
      @auxiliary_sites.concat(other.map { |c| Site.new(c,false,nil) })
      @sites.concat(@auxiliary_sites)
      self
    end

    def self.read(root)
      views,other = [],[]
      Dir.glob("#{root}/{app,lib,config}/**/*.{rb,erb,rake}").each do |path|
        next if File.symlink?(path) || path.include?("/vendor/")
        if path.end_with?(".erb")
          views.concat(ViewLimits.calls(File.read(path)))
        elsif !path.start_with?("#{root}/app/") || !path.end_with?(".rb")
          parsed = Prism.parse_file(path)
          other.concat(ResponseRoute.nodes(parsed.value).grep(Prism::CallNode)) if parsed.success?
        end
      end
      new.index(Prism.parse(Input.read(root)).value,views,other)
    end

    def verify(table,late,locations,rbs: nil)
      @lookup = CallerExpression.new(table,late)
      @lookup.prepare(@tree,locations,rbs)
      @lines = locations
      self
    end

    def matched?(site,key,products)
      return false unless @lookup && !site.view
      call = site.node
      if !site.owner
        return false unless Prism::ConstantPathNode === call.receiver && call.receiver.slice.start_with?("::")
      end
      owner = site.owner || ["::Object",false,""]
      return true if @lookup.constructor?(call,key,owner)
      return true if @lookup.resolve(call,owner,@lines)&.first == key
      return false unless site.owner && call.receiver
      id = input(call.receiver,owner,@seeds.keys)&.fetch(:source,nil)
      return false unless id && @lookup.stable?(@seeds.fetch(id),call,key)
      products << id
      true
    end

    def input(expr,key,ids)
      return {literal: TYPES.fetch(expr.type)} if TYPES.key?(expr.type)
      return unless key
      case expr
      when Prism::LocalVariableReadNode
        body = defs.fetch(key).first
        return unless expr.depth.zero? && body.parameters&.requireds&.any? { |p| p.respond_to?(:name) && p.name == expr.name }
        return if ResponseRoute.nodes(body).any? { |n| n.type.to_s.start_with?("local_variable_") && n.type != :local_variable_read_node }
        id = parameter_id(key,expr.name)
      when Prism::InstanceVariableReadNode
        return if key[1]
        id = field(key,expr.name)
      when Prism::CallNode
        return if expr.safe_navigation? || expr.block || expr.attribute_write?
        return unless @lookup
        return if %i[method_missing send public_send __send__ eval].include?(expr.name)
        dest, = @lookup.resolve(expr,key,@lines)
        return {source: method_id(dest)} if dest && ids.include?(method_id(dest))
        computed = @lookup.complete(expr,key)
        return computed if computed
        return unless !expr.receiver || Prism::SelfNode === expr.receiver
        owner,singleton,info = @lookup.lookup(key.first.delete_prefix("::"),key[1],expr.name.to_s)
        return unless Array === info && info[2] == expr.name.to_s
        return if info.first.to_s.start_with?("/runbox/app/")
        id = "external:" + JSON.generate([["::#{owner}",singleton,info[2]],nil])
      end
      {source: id} if id && ids.include?(id)
    end

    def evidence(key,params,param,ids,products)
      sites = @sites.filter_map do |site|
        label = EntryRoutes.route(key,site.node,params,site.view)
        [label,site] if label
      end
      return :absent if sites.empty?
      return :indirect if sites.any? { |label,_| !%i[ruby view constructor].include?(label) }
      return :unverified unless sites.all? { |_,site| matched?(site,key,products) }
      sites.map do |_,site|
        mode,expr = Binding.match(params,site.node).fetch(param.name)
        return :shape unless mode == :actual
        value = input(expr,site.owner,ids)
        return :unknown unless value
        [value,Prism::CallNode === expr]
      end
    end

    def entry_stop?(edge) = edge.stop == :no_visible_call

    def formals(params) = params.requireds.grep(Prism::RequiredParameterNode)

    def apply(row,inventory)
      g,ids,extra,fees,*rest = row
      copy = Graph.new
      copy.rows.merge!(g.rows)
      checks = fees.to_set.dup
      available = ids.to_set | extra
      @seeds = inventory.filter_map do |id,row|
        [id,row[1]] if available.include?(id) && ProductBaseline.category(row) == :product
      end.to_h
      @outcomes = {}
      g.rows.each do |id,edges|
        outcomes[id] = :unindexed if inventory[id]&.first == :untyped && edges.any? { |e| entry_stop?(e) }
      end
      defs.each do |key,ds|
        next unless ds.one? && (params = ds.first.parameters)
        formals(params).each do |param|
          id = parameter_id(key,param.name)
          next unless outcomes.key?(id)
          products = Set.new
          proof = evidence(key,params,param,available,products)
          if Symbol === proof
            outcomes[id] = proof
            next
          end
          outcomes[id] = :conditional

          copy.rows[id] = g.rows.fetch(id).reject { |e| entry_stop?(e) }
          gates = [[:coverage,method_id(key)]]
          products.each do |source|
            needs = %i[fixed_definitions receiver_ancestry]
            needs += %i[all_stores after_initialization field_identity] if source.start_with?("v:")
            copy.add(id,:receiver_evidence,source: source,requires: needs)
          end
          proof.each_with_index do |(value,nested),j|
            gates << [:producer,id,j] if nested
            needs = %i[all_calls argument_binding reviewed_entry fixed_definitions]
            if value.key?(:computed)
              value.fetch(:computed).each { |t| copy.add(id,:actual,literal: t,requires: needs | value.fetch(:needs)) }
            else
              needs += %i[after_initialization field_identity all_stores] if value[:source]&.start_with?("v:")
              needs << :external_coverage if value[:source]&.start_with?("external:")
              copy.add(id,:actual,**value,requires: needs)
            end
          end
          gates.each do |parts|
            token = "review:entry:" + JSON.generate(parts)
            copy.add(token,:review,stop: :outside) if checks.add?(token)
            copy.add(id,:gate,source: token)
          end
        end
      end
      [copy,ids,extra,checks,*rest]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "supply ROOT LOOKUP SNAPSHOT GEMS PRODUCT PREVIOUS for each app" unless ARGV.size == 24
  inputs = ARGV.each_slice(6).to_a
  rows = Chain::ProductRun.graphs(inputs)
  models = rows.zip(inputs).map do |row,(root,_,dir,gems,project,_)|
    inv = inventory(project)
    audit = Chain::LateNames.new
    audit.inventory(dir,gems)
    scan = Chain::ProductCallers.read(root)
    scan.verify(JSON.parse(File.read(File.join(dir,"out/table.json"))),audit.named,
      Chain::NominalCalls.locations(root),rbs: Chain::FixedContracts.load(root,gems))
    result = Chain::ProductBaseline.new(scan.apply(row,inv),inv)
    p scan.outcomes.values.tally
    result
  end
  p Chain::ProductBaseline.summary(models)
  p Chain::ProductOpportunities.bounds(models)
end
