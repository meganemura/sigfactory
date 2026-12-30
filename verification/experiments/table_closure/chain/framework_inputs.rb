# frozen_string_literal: true

require_relative "product_consumers"
require_relative "product_slices"

module Chain
  # Search the inverse dispatch relation, starting with a concrete host.
  # A lexical match alone does not establish that the caller runs on it.
  class FrameworkInputs < NominalCalls
    include LexicalDeclarations
    attr_reader :audit,:counts

    def index(root,pins)
      @pins = pins
      @audit,@files,@entries,@counts = {},{},{},Hash.new(0)
      @calls = Hash.new { |h,k| h[k]=[] }
      @mentions = Set.new
      @owners = {}.compare_by_identity
      @paths = {}.compare_by_identity
      @hosts = Hash.new { |h,k| h[k]=[] }
      @modules.each do |host,info|
        next unless info["class"]
        info.fetch("objects",[]).each { |owner| @hosts[owner] << host }
      end
      Dir.glob("{app,lib,config}/**/*.rb",base:root).sort.each do |path|
        result = Prism.parse_file(File.join(root,path))
        raise "invalid source" unless result.success?
        tree = result.value
        index_scopes(tree)
        declarations(tree).each do |key,body|
          defs[key] << body
          @paths[body] = "/runbox/app/#{path}"
          body.parameters&.compact_child_nodes&.each do |param|
            next unless param.respond_to?(:name)
            @entries[parameter_id(key,param.name)] = [key,body,param,"/runbox/app/#{path}"]
          end
          direct(body).each { |n| @owners[n] = key }
        end
        ResponseRoute.nodes(tree).each do |node|
          @calls[node.name.to_s] << node if Prism::CallNode===node
          @mentions << node.unescaped if Prism::SymbolNode===node || Prism::StringNode===node
        end
      end
      self
    end

    def direct(body)
      queue = [body]
      queue.each do |n|
        next if n!=body && (ExitSlice::NEST.include?(n.type) || Prism::BlockNode===n)
        queue.concat(n.compact_child_nodes)
      end
      queue.grep(Prism::CallNode)
    end

    def gem_file(path)
      return @files[path] if @files.key?(path)
      pin = @pins.pinned_source(path)
      return @files[path]=nil unless Array===pin
      parsed = Prism.parse_file(pin.last)
      return @files[path]=nil unless parsed.success?
      @counts[:files] += 1
      @files[path] = declarations(parsed.value).to_h do |key,body|
        [[*key,body.location.start_line],direct(body)]
      end
    end

    def ancestors(host,eigen)
      @modules.dig(host,eigen ? "itself" : "objects") || []
    end

    def sites(host,eigen)
      @per_host ||= {}
      @per_host[[host,eigen]] ||= begin
        hits = Hash.new { |h,k| h[k]=[] }
        opaque = false
        ancestors(host,eigen).each do |raw|
          side = raw.start_with?("<")
          owner = raw.delete_prefix("<").delete_suffix(">")
          methods = @modules.dig(owner,side ? "own" : "methods") || {}
          methods.each do |msg,entry|
            next unless Array===entry && entry.first.to_s.start_with?("/runbox/gems/")
            next unless lookup(host,eigen,msg)==[owner,side,entry]
            file = gem_file(entry.first)
            unless file
              opaque = true
              next
            end
            calls = file[["::#{owner}",side,msg,entry[1]]]
            next unless calls && entry[2]==msg
            calls.each do |call|
              next unless !call.receiver || Prism::SelfNode===call.receiver
              hits[call.name.to_s] << call
            end
          end
        end
        [hits,opaque]
      end
    end

    def constructor_calls(body,hosts)
      hits = []
      unresolved = false
      leaf_names = hosts.map { |h| h.split("::").last }
      (@calls["raise"]+@calls["fail"]).each do |site|
        arg = site.arguments&.arguments&.first
        if (Prism::ConstantReadNode===arg || Prism::ConstantPathNode===arg) && leaf_names.include?(arg.slice.split("::").last)
          throw :stop,:raise_constructor
        end
      end
      @calls["exception"].each do |site|
        throw :stop,:exception_constructor if leaf_names.include?(site.receiver&.slice&.split("::")&.last)
      end
      @calls["new"].each do |call|
        key = @owners[call]
        rev = call.receiver
        if Prism::ConstantReadNode===rev || Prism::ConstantPathNode===rev
          type = seed(rev,key || ["::Object",false,""])
          throw :stop,:constant if !type && leaf_names.include?(rev.slice.split("::").last)
          next unless type && hosts.include?(type.delete_prefix("singleton(::").delete_suffix(")"))
        elsif (!rev || Prism::SelfNode===rev) && key && key[1]
          klass = key.first.delete_prefix("::")
          next unless hosts.any? { |h| ancestors(h,true).include?("<#{klass}>") }
          throw :stop,:factory_owner unless hosts.include?(klass)
          decl = defs.fetch(key)
          line = decl.first.location.start_line
          target = lookup(klass,true,key.last)
          throw :stop,:factory_owner unless decl.one? && target &&
            target==[klass,true,[@paths.fetch(decl.first),line,key.last]]
        else
          # A zero-argument call cannot enter a method requiring an
          # argument. Anything else could be a compatible indirect site.
          unresolved = true if call.arguments || body.parameters.requireds.empty?
          next
        end
        hits << call
      end
      throw :stop,:no_constructor if hits.empty?
      throw :stop,:indirect_constructor if unresolved
      throw :stop,:factory unless hosts.all? { |h| lookup(h,true,"new")==["Class",false,0] }
      hits
    end


    def prove(id)
      key,body,param,path = @entries.fetch(id) { throw :stop,:scope }
      owner = key.first.delete_prefix("::")
      eigen,msg = key[1],key.last
      throw :stop,:definition unless defs[key].one? && lookup(owner,eigen,msg)==[owner,eigen,[path,body.location.start_line,msg]]
      throw :stop,:aggregate unless ProductConsumers::SCALAR.include?(param.type)
      hosts = @hosts[owner].dup
      hosts << owner if eigen
      hosts.uniq!
      hosts.select! { |h| lookup(h,eigen,msg)==[owner,eigen,[path,body.location.start_line,msg]] }
      throw :stop,:host if hosts.empty?
      opaque = false
      calls = if msg=="initialize" && !eigen
                constructor_calls(body,hosts)
              else
                hosts.flat_map do |host|
                  index,gap = sites(host,eigen)
                  opaque ||= gap
                  index.fetch(msg,[])
                end.uniq
              end
      throw :stop,:no_site if calls.empty?
      @counts[:candidates] += 1
      values = calls.map do |call|
        mapping = nominal_bindings(body.parameters,call)
        throw :stop,:binding unless Hash===mapping
        mode,arg = mapping[param.name]
        throw :stop,:binding unless %i[actual default].include?(mode)
        literal = LITERALS[arg.type]
        next literal if literal
        if Prism::SelfNode===arg && mode==:actual && !eigen && msg!="initialize"
          next "::#{owner}" if @modules.dig(owner,"class") && Graph.exact?("::#{owner}")
        end
        throw :stop,:unknown_value
      end
      @counts[:typed] += 1
      throw :stop,:unreadable if opaque
      throw :stop,:app_send unless @calls[msg].empty?
      throw :stop,:mention if @mentions.include?(msg)
      values.uniq
    end

    def apply(model)
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.grep(/^p:/).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        result = catch(:stop) { prove(id) }
        audit[id] = result
        next unless Array===result
        graph.rows[id] = graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        gate = "review:framework:#{id}"
        prices[gate] = :review
        graph.add(gate,:review,stop: :outside)
        graph.add(id,:gate,source:gate)
        result.each do |t|
          graph.add(id,:framework,literal:t,requires:%i[fixed_definitions entry_coverage host_coverage])
        end
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
