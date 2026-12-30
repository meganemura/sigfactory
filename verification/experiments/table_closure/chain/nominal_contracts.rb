# frozen_string_literal: true

require "rbs"
require "open3"
require_relative "nominal_calls"

module Chain
  class FixedContracts
    def self.load(root,gems)
      version = File.read(File.join(root,"Gemfile.lock"))[/^    rbs \(([^)]+)\)$/,1]
      raise "Missing RBS pin" unless version
      dirs = Dir.glob(File.join(gems,"ruby/*/gems/rbs-#{version}/core"))
      raise "Missing or ambiguous core" unless dirs.one?
      pins = File.read(File.join(root,"Gemfile.lock")).scan(/^    ([\w.-]+) \(([^)]+)\)$/).map { |n,v| "#{n}-#{v}" }
      git_pins = {}
      File.read(File.join(root,"Gemfile.lock")).split(/\n{2,}/).grep(/\AGIT\n/).each do |entry|
        rev = entry[/^  revision: ([a-f0-9]{40})$/,1]
        next unless rev
        entry.scan(/^    ([\w.-]+) \(/).flatten.each { |name| git_pins[[name,rev[0,12]]] = rev }
      end
      new(Pathname(dirs.first),gems: gems,pins: pins.to_set,git_pins: git_pins)
    end

    # Bundler exports may lack .git. Check each source against the complete
    # locked revision in an explicitly supplied local object cache.
    def git_source(path)
      match = path.match(%r{\A/runbox/gems/ruby/[\d.]+/bundler/gems/([\w.-]+-([a-f0-9]{12}))/(([\w.-]+)/)?lib/[\w./-]+\.rb\z})
      return :unsupported_layout unless match && !path.split("/").include?("..")
      checkout,prefix,subdir,package = match.captures
      package ||= checkout.delete_suffix("-#{prefix}")
      revision = @git_pins[[package,prefix]]
      return :revision_missing unless revision
      return :cache_missing unless @cache
      repo = File.join(@cache,"fetch-#{checkout}")
      return :cache_missing unless File.directory?(File.join(repo,".git"))
      source = File.join(@gems,path.delete_prefix("/runbox/gems/"))
      return :source_missing unless File.file?(source)
      return :unverified_path unless File.realpath(source) == source
      relative = path.split("/#{checkout}/",2).last
      bytes,_,status = Open3.capture3({"GIT_NO_LAZY_FETCH"=>"1"},"git","-C",repo,"cat-file","blob","#{revision}:#{relative}",binmode: true)
      return :blob_missing unless status.success?
      return :source_mismatch unless bytes == File.binread(source)
      [source.delete_suffix(relative) + subdir.to_s.delete_suffix("/"),source]
    end

    def pinned_source(path)
      if @gems && path.include?("/bundler/gems/")
        return (@verified_git ||= {})[path] ||= git_source(path)
      end
      match = path.match(%r{\A/runbox/gems/(ruby/[\d.]+/gems/([\w.-]+))/lib/[a-zA-Z0-9_./-]+\.rb\z})
      return :unverified_path unless @gems && match && @pins.include?(match[2])
      root = File.join(@gems,match[1])
      source = File.join(@gems,path.delete_prefix("/runbox/gems/"))
      return :source_missing unless File.file?(source)
      return :unverified_path unless File.realpath(source) == source
      [root,source]
    rescue SystemCallError
      :unreadable
    end

    def gem_contract(path,owner,eigen,message,actual: nil,receiver: nil,keywords: [],intermediate: false)
      pair = pinned_source(path)
      return pair if Symbol === pair
      root, = pair
      dir = File.join(root,"sig")
      return :no_signature_files unless File.directory?(dir) && File.realpath(dir) == dir
      return :unverified_signature_tree if path.include?("/bundler/gems/")
      files = Dir.glob("#{dir}/**/*.rbs")
      return :no_signature_files if files.empty?
      return :unverified_path unless files.all? { |p| File.realpath(p) == p }
      contracts = @bundles[dir] ||= self.class.new(@core,signature_dir: dir)
      return yield(contracts) if block_given?
      if actual
        return contracts.resolve(owner,eigen,message,actual.size,actual,receiver: receiver,keywords: keywords,intermediate: intermediate) || :no_match
      end
      contracts.invariant(owner,eigen,message) || :no_invariant
    rescue RBS::BaseError, SystemCallError
      :unreadable
    end

    def initialize(core,gems: nil,pins: Set.new,signature_dir: nil,git_pins: {},cache: ENV["KEYSTONE_GIT_CACHE"])
      @git_pins,@cache = git_pins,cache
      @core,@gems,@pins,@signature_dir = core,gems,pins,signature_dir
      @bundles = {}
      loader = RBS::EnvironmentLoader.new(core_root: core)
      loader.add(path: Pathname(signature_dir)) if signature_dir
      @env = RBS::Environment.from_loader(loader).resolve_type_names
      @builder = RBS::DefinitionBuilder.new(env: @env)
    end

    # Only the dispatch retry can consume these names. Never give an
    # erased generic or a class object to the scored label selector.
    def dispatch_members(type)
      case type
      when RBS::Types::Union then type.types.flat_map { |t| dispatch_members(t) }
      when RBS::Types::Optional then dispatch_members(type.type) + ["nil"]
      when RBS::Types::ClassInstance
        return [type.name.to_s] if %w[::Array ::Hash ::Set].include?(type.name.to_s)
        [type.to_s]
      else [type.to_s]
      end
    end

    def dispatch_name?(value)
      %w[::Set ::Proc].include?(value) ||
        value&.match?(/\Asingleton\(::[A-Z]\w*(?:::[A-Z]\w*)*\)\z/)
    end

    def select(types,argc,actual = [],keywords: [],block: false,receiver: nil,intermediate: false,implicit: Set.new)
      return unless types.all? { |m| RBS::Types::Function === m.type }
      matches = types.select do |m|
        f = m.type
        min = f.required_positionals.size + f.trailing_positionals.size
        # Do not choose between keyword passing and positional hash conversion.
        if !keywords.empty? && f.required_keywords.empty? && f.optional_keywords.empty? &&
            !f.rest_keywords && argc + 1 >= min && (f.rest_positionals || argc + 1 <= min + f.optional_positionals.size)
          return
        end
        (block ? m.block : !m.block&.required) && (f.required_keywords.keys - keywords).empty? &&
          (f.rest_keywords || (keywords - f.required_keywords.keys - f.optional_keywords.keys).empty?) && argc >= min &&
          (f.rest_positionals || argc <= min + f.optional_positionals.size)
      end
      actual.each_with_index do |type,i|
        next unless type && matches.all? { |m| %w[::Integer ::Float ::Complex ::Rational ::String ::Symbol].include?(m.type.required_positionals[i]&.type.to_s) }
        matches = matches.select { |m| m.type.required_positionals[i].type.to_s == type }
      end
      return if matches.empty? || matches.any? { |m| m.to_s.match?(/\buntyped\b/) }
      return matches if intermediate == :signatures
      values = matches.flat_map do |m|
        result = m.type.return_type
        next dispatch_members(result) if intermediate == :dispatch
        if intermediate && RBS::Types::ClassInstance === result && %w[::Array ::Hash].include?(result.name.to_s)
          next [result.name.to_s]
        end
        result.to_s.split(" | ").flat_map do |name|
          name.end_with?("?") ? [name.delete_suffix("?"),"nil"] : [name]
        end
      end
      values.map! { |value| value == "self" ? receiver : value }
      values << "nil" if matches.any? { |m| implicit.include?(m) }
      return unless values.all? do |value|
        Graph.exact?(value) || (intermediate && %w[::Array ::Hash].include?(value)) ||
          (intermediate == :dispatch && dispatch_name?(value))
      end
      [values.to_set,matches.map(&:to_s)]
    end

    def implicit_nil(method)
      method.defs.filter_map do |d|
        d.type if d.each_annotation.any? { |a| a.string == "implicitly-returns-nil" }
      end.to_set
    end

    # External tokens omit arity. A single result must cover every overload.
    def invariant(owner,eigen,message)
      name = RBS::TypeName.parse("::#{owner}")
      return unless @env.class_decls.key?(name)
      definition = eigen ? @builder.build_singleton(name) : @builder.build_instance(name)
      method = definition.methods[message.to_sym]
      return unless method && method.defined_in == name
      types = method.method_types
      if @signature_dir
        return unless types.all? { |t| t.location&.buffer&.name.to_s.start_with?("#{@signature_dir}/") }
      end
      return unless types.all? { |m| RBS::Types::Function === m.type && !m.to_s.match?(/\buntyped\b/) }
      results = types.map { |m| m.type.return_type.to_s }.uniq
      return unless implicit_nil(method).empty? || results == ["nil"]
      return unless results.one? && Graph.exact?(results.first)
      [results.first,types.map { |m| [owner,eigen,message,m.to_s] }]
    end

    def resolve(owner,eigen,message,argc,actual = [],keywords: [],block: false,receiver: nil,intermediate: false)
      name = RBS::TypeName.parse("::#{owner}")
      return unless @env.class_decls.key?(name)
      definition = eigen ? @builder.build_singleton(name) : @builder.build_instance(name)
      method = definition.methods[message.to_sym]
      return unless method && method.defined_in == name
      if @signature_dir
        return unless method.method_types.all? { |t| t.location&.buffer&.name.to_s.start_with?("#{@signature_dir}/") }
      end
      values,used = select(method.method_types,argc,actual,keywords: keywords,block: block,receiver: receiver,intermediate: intermediate,implicit: implicit_nil(method))
      [values,used.map { |sig| [owner,eigen,message,sig] }] if values
    end
  end

  class NominalContracts < NominalCalls
    attr_reader :contracts, :types, :pending

    def contract_arguments(call)
      args = (expanded_call(call).arguments&.arguments || []).dup
      keywords = []
      if Prism::KeywordHashNode === args.last
        args.pop.elements.each do |pair|
          return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
          keywords << pair.key.unescaped.to_sym
        end
        return unless keywords.uniq.size == keywords.size
      end
      return if args.any? { |a| %i[splat_node keyword_hash_node forwarding_arguments_node].include?(a.type) }
      [args,keywords]
    end

    def contract(call,key,rbs,intermediate: false)
      return unless Prism::CallNode === call && call.receiver && !call.block &&
        !call.safe_navigation? && !call.attribute_write? && call.name != :method_missing
      args,keywords = contract_arguments(call)
      return unless args
      return if Prism::LocalVariableReadNode === call.receiver
      inner = []
      values = case call.receiver
               when Prism::ArrayNode then ["::Array"]
               when Prism::HashNode then ["::Hash"]
               else
                 seeded = seed(call.receiver,key,receiver: true)
                 if seeded
                   [seeded]
                 else
                   result,inner = contract(call.receiver,key,rbs,intermediate: true)
                   return unless result
                   result
                 end
               end
      output = Set.new
      values.each do |type|
        name = type.delete_prefix("singleton(").delete_suffix(")").delete_prefix("::")
        name = {"nil"=>"NilClass","true"=>"TrueClass","false"=>"FalseClass"}.fetch(name,name)
        owner,eigen,info = lookup(name,type.start_with?("singleton("),call.name.to_s)
        return unless info == 0
        resolved,used = rbs.resolve(owner,eigen,call.name.to_s,args.size,args.map { |arg| LITERALS[arg.type] },receiver: type,keywords: keywords,intermediate: intermediate)
        return unless resolved
        output.merge(resolved)
        inner |= used
      end
      [output,inner]
    end

    attr_reader :initializer_candidates, :literal_chains

    # A begins after eager loading. Record the contract implied by the
    # final table, but do not feed it into seeds or scored signatures.
    def inspect_initializers(rbs)
      @initializer_candidates = {}
      @literal_chains = 0
      @initializer_calls.each do |full,(owner,expr)|
        root = expr
        root = root.receiver while Prism::CallNode === root
        if Prism::ConstantReadNode === root || Prism::ConstantPathNode === root
          key = ["::#{owner}",true,"<constant>"]
          type = seed(expr,key)
          result = Graph.exact?(type) ? [Set[type],[]] : (contract(expr,key,rbs) if rbs)
          @initializer_candidates[full] = result if result
          next
        end
        next unless root && (LITERALS.key?(root.type) || %i[array_node hash_node].include?(root.type))
        @literal_chains += 1
        result = contract(expr,["::#{owner}",true,"<constant>"],rbs) if rbs
        @initializer_candidates[full] = result if result
      end
    end

    def literal_exits(node,receiver = nil,locals = nil,&nested)
      case node
      when Prism::LocalVariableReadNode
        write = locals&.[](node.name)
        return [nil] unless write && node.depth.zero? && write.location.end_offset <= node.location.start_offset
        literal_exits(write.value,receiver,locals,&nested)
      when Prism::LocalVariableWriteNode
        locals && node.depth.zero? ? literal_exits(node.value,receiver,locals,&nested) : [nil]
      when Prism::CallNode
        return [nil] unless nested && !node.block && !node.attribute_write? && !node.safe_navigation?
        targets = node.receiver ? literal_exits(node.receiver,receiver,locals,&nested) : [receiver]
        targets.uniq.flat_map { |type| type ? nested.call(type,node) : [nil] }
      when Prism::SelfNode then [receiver]
      when nil then ["nil"]
      when Prism::StatementsNode then literal_exits(node.body.last,receiver,locals,&nested)
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        args.size <= 1 ? literal_exits(args.first,receiver,locals,&nested) : [nil]
      when Prism::IfNode then literal_exits(node.statements,receiver,locals,&nested) + literal_exits(node.subsequent,receiver,locals,&nested)
      when Prism::UnlessNode then literal_exits(node.statements,receiver,locals,&nested) + literal_exits(node.else_clause,receiver,locals,&nested)
      when Prism::ElseNode then literal_exits(node.statements,receiver,locals,&nested)
      when Prism::CaseNode
        node.conditions.flat_map { |arm| literal_exits(arm.statements,receiver,locals,&nested) } + literal_exits(node.else_clause,receiver,locals,&nested)
      else [LITERALS[node.type]]
      end
    end

    def forwarded_bodies(nodes)
      bodies = Hash.new { |h,k| h[k] = [] }
      nodes.grep(Prism::StatementsNode).each do |scope|
        bindings = {}
        scope.body.each do |stmt|
          if Prism::LocalVariableWriteNode === stmt
            bindings[stmt.name] = stmt.value if stmt.depth.zero?
            next
          end
          next unless Prism::CallNode === stmt && %i[define_method define_singleton_method].include?(stmt.name)
          args = stmt.arguments&.arguments
          next unless args && args.first && (Prism::SymbolNode === args.first || Prism::StringNode === args.first)
          expr = if args.size == 2 && !stmt.block
                   args.last
                 elsif args.one? && Prism::BlockArgumentNode === stmt.block
                   stmt.block.expression
                 end
          if Prism::LocalVariableReadNode === expr
            next unless expr.depth.zero?
            writes = nodes.count { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) && n.name == expr.name }
            next unless writes == 1
            next if nodes.grep(Prism::CallNode).any? { |c| %i[binding eval local_variable_set].include?(c.name) }
            expr = bindings[expr.name]
          end
          block = case expr
                  when Prism::LambdaNode then expr
                  when Prism::CallNode
                    expr.block if !expr.receiver && !expr.arguments && %i[proc lambda].include?(expr.name) && Prism::BlockNode === expr.block
                  end
          next unless block
          bodies[[block.location.start_line,args.first.unescaped]] << block
        end
      end
      bodies
    end

    def positional_shape?(params,call)
      Hash === nominal_bindings(params,call)
    end

    def gem_literal(source,line,message,call: nil,receiver: nil,&nested)
      @gem_defs ||= {}
      index,sites,forwarded = @gem_defs[source] ||= begin
        tree = Prism.parse_file(source)
        return :unreadable unless tree.success?
        nodes = ResponseRoute.nodes(tree.value)
        defs = nodes.grep(Prism::DefNode).group_by { |d| [d.location.start_line,d.name.to_s] }
        sites = nodes.grep(Prism::CallNode).group_by do |call|
          Prism::BlockNode === call.block ? call.block.location.start_line : call.location.start_line
        end
        [defs,sites,forwarded_bodies(nodes)]
      end
      entries = index.fetch([line,message],[]) + forwarded.fetch([line,message],[])
      if entries.empty?
        calls = sites.fetch(line,[])
        generators = calls.select { |c| %i[define_method define_singleton_method].include?(c.name) }
        if generators.empty?
          return :eval_site if calls.any? { |c| %i[eval class_eval module_eval].include?(c.name) }
          return :attribute_site if calls.any? { |c| %i[attr_reader attr_accessor attr_writer].include?(c.name) }
          return :other_block if calls.any? { |c| Prism::BlockNode === c.block }
          return :no_body
        end
        return :ambiguous_generator unless generators.one? && calls.count { |c| c.block } == 1
        generator = generators.first
        args = generator.arguments&.arguments
        return :indirect_generator unless Prism::BlockNode === generator.block && args&.one?
        arg = args.first
        return :computed_name unless Prism::StringNode === arg || Prism::SymbolNode === arg
        return :name_mismatch unless arg.unescaped == message
        d = generator.block
      else
        return :no_body unless entries.one?
        d = entries.first
      end
      nodes = ResponseRoute.nodes(d)
      return :control if nodes.any? do |n|
        # Only literal/self exits are accepted below. A block call used as
        # an exit therefore stays unknown. Nonlocal returns can bypass the
        # tail even when the call value is discarded.
        if call && Prism::DefNode === d && Prism::BlockNode === n
          next ResponseRoute.nodes(n).any? { |part| Prism::ReturnNode === part }
        end
        n != d && (%i[def_node block_node lambda_node rescue_node ensure_node yield_node
          class_node module_node singleton_class_node break_node retry_node redo_node].include?(n.type) ||
          (Prism::CallNode === n && %i[eval binding instance_eval class_eval module_eval].include?(n.name)))
      end
      if call
        return :generated unless Prism::DefNode === d
        return :shape unless positional_shape?(d.parameters,call)
        exits = [d.body] + nodes.grep(Prism::ReturnNode)
        # Only direct assignments dominate later reads. Include captured
        # and compound writes in the exclusion check, even inside blocks.
        locals = {}
        if Prism::StatementsNode === d.body && nodes.grep(Prism::CallNode).none? { |c| c.name == :local_variable_set }
          writes = nodes.select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }.group_by(&:name)
          d.body.body.grep(Prism::LocalVariableWriteNode).each do |w|
            locals[w.name] = w if w.depth.zero? && writes[w.name].one?
          end
        end
        types = exits.flat_map { |expr| literal_exits(expr,receiver,locals,&nested) }.to_set
        return :other_exit unless types.all? { |type| Graph.exact?(type) }
        return Set["bool"] if types == Set["true","false"]
        return types
      end
      types = (literal_exits(d.body) + nodes.grep(Prism::ReturnNode).flat_map { |r| literal_exits(r) }).uniq
      return :other_exit if types.include?(nil)
      return "bool" if types.sort == %w[false true]
      types.one? ? types.first : :union
    rescue SystemCallError
      :unreadable
    end

    attr_reader :external_status

    def attach_external(graph,tokens,rbs)
      @external_status = {}
      tokens.each do |token|
        next unless token.start_with?("external:")
        (scope,eigen,message),arity = JSON.parse(token.delete_prefix("external:"))
        next unless arity.nil?
        owner = scope.delete_prefix("::")
        dest = lookup(owner,eigen,message)
        @external_status[token] = :missing
        next unless dest && dest.take(2) == [owner,eigen]
        info = dest.last
        if Array === info
          path = info.first.to_s
          @external_status[token] = if path.start_with?("/runbox/app/")
                                      :app
                                    elsif path.include?("/gems/")
                                      :gem
                                    else
                                      :other
                                    end
          next unless @external_status[token] == :gem && info[2] == message && message != "method_missing" && rbs
          result = rbs.gem_contract(path,owner,eigen,message)
          if result == :no_signature_files
            _,source = rbs.pinned_source(path)
            literal = gem_literal(source,info[1],message)
            @external_status[token] = literal
            next if Symbol === literal
            edges = graph.rows.fetch(token,[])
            next unless edges.one? && edges.first.kind == :contract && edges.first.stop == :outside
            needs = edges.first.requires | %i[fixed_definitions body_identity ordinary_control exit_coverage]
            graph.rows[token] = [edges.first.with(stop: nil,literal: literal,requires: needs)]
            @external_status[token] = :literal
            next
          end
          if Symbol === result
            @external_status[token] = result
            next
          end
          type,used = result
        else
          @external_status[token] = :unsupported
          next unless info == 0 && rbs && message != "method_missing"
          type,used = rbs.invariant(owner,eigen,message)
        end
        edges = graph.rows.fetch(token,[])
        next unless type && edges.one? && edges.first.kind == :contract && edges.first.stop == :outside
        graph.rows[token] = [edges.first.with(stop: nil,literal: type,requires: edges.first.requires | [:fixed_definitions,:rbs])]
        contracts[token] = used
        @external_status[token] = :verified
      end
    end

    def apply(row,tree,locations,rbs)
      graph,*rest = connect(row,tree,locations)
      inspect_initializers(rbs)
      @contracts = {}
      attach_external(graph,row[2] || [],rbs)
      @pending = {}
      @types = {}
      defs.each do |key,ds|
        next unless ds.one? && key.last != "initialize"
        id = method_id(key)
        edges = graph.rows.fetch(id,[])
        paths = edges.reject { |e| e.kind == :gate }
        next unless paths.one? && paths.first.kind == :return && paths.first.stop
        body = ds.first.body
        next unless Prism::StatementsNode === body
        next if ResponseRoute.nodes(body).any? { |x| %i[return_node def_node block_node lambda_node].include?(x.type) }
        values,signatures = contract(body.body.last,key,rbs)
        next unless values
        types[id] = values
        unless values.one?
          pending[id] = signatures
          next
        end
        contracts[id] = signatures
        graph.rows[id] = [Edge.new(:return,nil,values.first,nil,[:body_identity,:fixed_definitions,:rbs],nil)]
      end
      [graph,*rest]
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(5).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  rows = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  scans = []
  data = rows.map.with_index do |row,i|
    root,_,_,dir,gems = inputs[i]
    tree = Prism.parse(Input.read(root)).value
    audit = Chain::LateNames.new
    audit.inventory(dir,gems)
    p app: i, leaks: audit.leaks
    table = JSON.parse(File.read(File.join(dir,"out/table.json")))
    scans << Chain::NominalContracts.new(table,audit.named)
    Chain::CaseStrings.extend_row(row,tree)
  end
  trial = data.map.with_index do |row,i|
    scans[i].apply(row,Prism.parse(Input.read(inputs[i].first)).value,Chain::NominalContracts.locations(inputs[i].first),Chain::FixedContracts.load(inputs[i].first,inputs[i].last))
  end
  results = {original: Chain::PaidLimits.measure(data,nil),
             reserved: Chain::PaidLimits.measure(data,nil,reserved: 4),
             calls: Chain::PaidLimits.measure(trial,nil,reserved: 4)}
  p signatures: scans.flat_map { |s| s.contracts.values.flatten(1) }.uniq.size, direct: scans.sum { |s| s.contracts.size }, pending: scans.sum { |s| s.pending.size }
  projects = inputs.map { |args| args[2] }
  Chain::PaidLimits.report(data,results,projects)
  scans.each_with_index do |scan,i|
    labels = inventory(projects[i])
    graph = trial[i].first
    bound = scan.arguments.rows.keys.select { |id| graph.rows[id].equal?(scan.arguments.rows[id]) }
    results = graph.close.slice(*(scan.contracts.keys | scan.added.keys | scan.returns.keys | bound))
    p app: i, verified: scan.verified.size, candidates: scan.arguments.rows.size,
      audit: results.map { |id,a| status,type = labels[id]; status == :typed ? (type == a.type ? :equal : :different) : status }.tally
  end
end
