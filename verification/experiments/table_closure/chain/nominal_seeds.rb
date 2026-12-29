# frozen_string_literal: true

require_relative "case_strings"
require_relative "late_names"

module Chain
  class NominalSeeds < Source
    LITERALS = {string_node: "::String", integer_node: "::Integer", float_node: "::Float",
      symbol_node: "::Symbol", true_node: "true", false_node: "false", nil_node: "nil"}.freeze
    attr_reader :added

    def initialize(table,late,known = {})
      super()
      @modules = table.fetch("modules")
      @constants = table.fetch("constants").to_set
      @shadow = @constants | table.fetch("others",[]) | table.fetch("later",[])
      @ordinary = table.fetch("others",[]).to_set - table.fetch("later",[])
      @late = late
      @known = known
      @added = {}
    end

    def lookup(name,singleton,message)
      chain = @modules.dig(name,singleton ? "itself" : "objects")
      lookup_chain(chain,message)
    end

    def lookup_chain(chain,message)
      return unless chain
      return if chain.any? { |raw| @late.include?([raw.delete_prefix("<").delete_suffix(">"),message]) }
      chain.each do |raw|
        eigen = raw.start_with?("<")
        owner = raw.delete_prefix("<").delete_suffix(">")
        methods = @modules.dig(owner,eigen ? "own" : "methods")
        return unless methods
        return [owner,eigen,methods[message]] if methods.key?(message)
      end
      nil
    end

    def known_type(id)
      value = @known[id]
      value = value.type if Answer === value
      value if String === value && Graph.exact?(value)
    end

    # Record actual lexical nesting. A qualified class header does not
    # introduce the enclosing namespaces of its textual path.
    def index_scopes(node,nesting = [])
      case node
      when Prism::ClassNode, Prism::ModuleNode
        path = node.constant_path.slice
        return if !nesting.empty? && path.include?("::")
        return unless path.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        name = [nesting.first,path.delete_prefix("::")].compact.join("::")
        return unless @modules.key?(name)
        if Prism::StatementsNode === node.body
          node.body.body.grep(Prism::ConstantWriteNode).each do |write|
            full = "#{name}::#{write.name}"
            next unless @ordinary.include?(full) && @unique_writes&.include?(write)
            if LITERALS.key?(write.value.type)
              @literal_constants[full] = LITERALS.fetch(write.value.type)
            elsif Prism::CallNode === write.value
              call = write.value
              @initializer_calls[full] = [name,call]
              # Ruby assigns the RHS on normal completion, irrespective
              # of the writer method active during eager loading.
              if call.attribute_write? && !call.safe_navigation? && !call.block
                rhs = call.arguments&.arguments&.last
                @literal_constants[full] = LITERALS[rhs.type] if rhs && LITERALS.key?(rhs.type)
              end
            end
          end
        end
        index_scopes(node.body,[name,*nesting]) if node.body
        return
      when Prism::SingletonClassNode then return
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        (@scopes ||= {})[node] = nesting unless nesting.empty?
      end
      node.compact_child_nodes.each { |child| index_scopes(child,nesting) }
    end

    def scoped_name(expr,owner,name)
      nesting = @scopes&.fetch(expr,nil)
      return unless nesting && nesting.first == owner && @modules.dig(owner,"class")
      chain = @modules.dig(owner,"objects")
      return unless chain && chain.include?("Object")
      head,tail = name.split("::",2)
      (nesting + chain).each do |scope|
        candidate = scope == "Object" ? head : "#{scope}::#{head}"
        next unless @shadow.include?(candidate)
        return unless @constants.include?(candidate)
        return [candidate,tail].compact.join("::")
      end
      nil
    end

    def index_literal_writes(tree)
      @literal_constants = {}
      @unique_writes = Set.new
      @initializer_calls = {}
      writes = Hash.new { |h,k| h[k] = [] }
      ResponseRoute.nodes(tree).each do |n|
        if Prism::CallNode === n && %i[const_set remove_const autoload].include?(n.name)
          arg = n.arguments&.arguments&.first
          return unless Prism::SymbolNode === arg || Prism::StringNode === arg
          writes[arg.unescaped.to_sym] << n
        elsif Prism::CallNode === n && %i[eval instance_eval class_eval module_eval].include?(n.name)
          # Unnamed dynamic definitions remain in the existing A leak census.
          n.arguments&.slice.to_s.scan(/\b[A-Z]\w*\b/).each { |name| writes[name.to_sym] << n }
        elsif n.type.to_s.match?(/\Aconstant_.*(write|target)_node\z/)
          name = n.respond_to?(:target) ? n.target.name : n.name
          writes[name] << n
        end
      end
      writes.each_value do |list|
        w = list.first
        @unique_writes << w if list.one? && Prism::ConstantWriteNode === w
      end
    end

    def seed(expr,key,receiver: false)
      return unless expr
      owner = key.first.delete_prefix("::")
      case expr
      when Prism::SelfNode
        return unless @modules.dig(owner,"class")
        key[1] ? "singleton(::#{owner})" : "::#{owner}"
      when Prism::ConstantReadNode, Prism::ConstantPathNode
        if Prism::ConstantReadNode === expr && @scopes&.dig(expr,0) == owner
          literal = @literal_constants&.fetch("#{owner}::#{expr.name}",nil)
          return literal if literal
        end
        name = expr.slice.delete_prefix("::")
        unless expr.slice.start_with?("::")
          suffix = "::#{name.split("::").first}"
          if @shadow.any? { |n| n.end_with?(suffix) }
            name = scoped_name(expr,owner,name)
          end
        end
        return unless @constants.include?(name)
        return unless @modules.dig(name,"class") || (receiver && @modules.dig(name,"class") == false)
        "singleton(::#{name})"
      when Prism::CallNode
        return unless expr.name == :new && !expr.block && !expr.safe_navigation?
        return unless Prism::ConstantReadNode === expr.receiver || Prism::ConstantPathNode === expr.receiver
        type = seed(expr.receiver,key)
        return unless type&.start_with?("singleton(")
        name = type.delete_prefix("singleton(::").delete_suffix(")")
        "::#{name}" if lookup(name,true,"new") == ["Class",false,0]
      when Prism::LocalVariableReadNode
        known_type(parameter_id(key,expr.name)) if expr.depth.zero? && parameters.fetch(key,[]).include?(parameter_id(key,expr.name)) && !@rebound.include?(expr.name)
      else LITERALS[expr.type]
      end
    end

    def extend_row(row,tree)
      g,*rest = row
      copy = Graph.new
      copy.rows.merge!(g.rows)
      index_literal_writes(tree)
      index_scopes(tree)
      scan(tree)
      defs.each do |key,ds|
        next unless ds.one? && key.last != "initialize"
        id = method_id(key)
        edges = g.rows.fetch(id,[])
        next unless edges.one? && edges.first.kind == :return && edges.first.stop
        body = ds.first.body
        next unless Prism::StatementsNode === body && body.body.one?
        expr = body.body.first
        next if ResponseRoute.nodes(expr).any? { |n| %i[return_node break_node def_node lambda_node block_node].include?(n.type) }
        params = ds.first.parameters
        if params && params.compact_child_nodes == params.requireds && params.requireds.all? { |p| Prism::RequiredParameterNode === p }
          parameters[key] = params.requireds.map { |p| parameter_id(key,p.name) }
        end
        @rebound = Set.new
        type = seed(expr,key)
        next unless Graph.exact?(type)
        next if Prism::LocalVariableReadNode === expr # Keep paid source dependencies intact.
        added[id] = type
        copy.rows[id] = [edges.first.with(stop: nil,literal: type,requires: edges.first.requires | [:body_identity,:fixed_definitions])]
      end
      [copy,*rest]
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
    scans << Chain::NominalSeeds.new(table,audit.named)
    Chain::CaseStrings.extend_row(row,tree)
  end
  trial = data.map.with_index do |row,i|
    scans[i].extend_row(row,Prism.parse(Input.read(inputs[i].first)).value)
  end
  results = {original: Chain::PaidLimits.measure(data,nil),
             reserved: Chain::PaidLimits.measure(data,nil,reserved: 4),
             seed: Chain::PaidLimits.measure(trial,nil,reserved: 4)}
  projects = inputs.map { |args| args[2] }
  Chain::PaidLimits.report(data,results,projects)
  scans.each_with_index do |scan,i|
    labels = inventory(projects[i])
    p app: i, audit: scan.added.map { |id,t| status,type = labels[id]; status == :typed ? (type == t ? :equal : :different) : status }.tally
  end
end
