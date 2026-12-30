# frozen_string_literal: true

require_relative "product_slices"
require_relative "replay_dispatch"

module Chain
  # The alternate checker nominates a row, never a seed. Reconstruct
  # all its normal exits, including an implicit nil or early return.
  class CheckedExits < NominalSeeds
    attr_reader :audit,:contracts

    def initialize(table,late,pins)
      super(table,late)
      @pins = pins
      @audit = {}
      @contracts = {}
      @paths = {}.compare_by_identity
    end

    def index(root,scarp)
      @scarp = scarp
      Dir.glob("{app,lib}/**/*.rb",base: root).sort.each do |path|
        result = Prism.parse_file(File.join(root,path))
        raise "unread source" unless result.success?
        index_scopes(result.value)
        scan(result.value)
        ResponseRoute.nodes(result.value).grep(Prism::DefNode).each { |d| @paths[d] = path }
      end
      @declared = ReplayDispatch.new({"modules"=>{},"constants"=>[]},Set.new).signatures(root)
      facts = JSON.parse(File.read(File.join(root,".sigfactory/facts.json")))
      @columns = facts.fetch("models").to_h do |model|
        [model.fetch("name"),model.fetch("attributes").select { |a| a["null"]==false }.to_h { |a| [a["name"],a["reads"]] }]
      end
      self
    end

    def self.answers(rows)
      rows.group_by { |_,_,owner,sg,name,*_| "m:#{owner}#{sg ? "." : "#"}#{name}" }.transform_values do |group|
        next unless group.one?
        row = group.first
        types = ([row[5]] + row[6]) - ["bot"]
        next if types.empty? || types.any? { |t| !t.is_a?(String) }
        next if types.any? { |t| t.match?(/\b(?:untyped|top|void|BasicObject|Object|self)\b/) }
        row
      end
    end

    def site(call)
      l = call.location
      pos = [l.start_line,l.start_character_column,l.end_line,l.end_character_column]
      steep = @nodes.select { |r| r.take(4)==pos }
      calls = @calls.select do |r|
        r["start"].values_at("line","column") == pos.take(2) &&
          r["method_name"] == call.name.to_s && r["kind"]=="typed" &&
          (call.block || r["end"].values_at("line","column")==pos.last(2))
      end
      throw :stop,:position unless steep.one? && calls.one?
      row = calls.first
      throw :stop,:disagreement unless row["return_type"] == steep.first[5]
      row
    end

    def reader(node,key)
      return ProductCallers::TYPES[node.type] if ProductCallers::TYPES.key?(node.type)
      throw :stop,:receiver unless Prism::CallNode === node && !node.receiver && !node.arguments && !node.block && !key[1]
      owner = key.first.delete_prefix("::")
      name = node.name.to_s
      type = @columns.dig(owner,name)
      throw :stop,:column unless type && Graph.exact?(type) && @declared[[owner,name]]==type
      throw :stop,:subclass if @modules.any? { |k,v| k!=owner && v.fetch("objects",[]).include?(owner) }
      entry = lookup(owner,false,name)
      throw :stop,:reader unless entry && entry.first=="#{owner}::GeneratedAttributeMethods" &&
        entry.last.is_a?(Array) && entry.last[2]==name
      throw :stop,:column unless site(node)["return_type"]==type
      @products["column:#{owner}##{name}"] = type
      type
    end

    def constructor(node,key)
      return unless node.name==:new && node.receiver && !node.safe_navigation?
      type = seed(node.copy(block: nil),key)
      return unless Graph.exact?(type)
      if node.block
        throw :stop,:block unless Prism::BlockNode === node.block
        escapes = %i[break_node return_node redo_node retry_node]
        throw :stop,:escape if ResponseRoute.nodes(node.block).any? { |part| escapes.include?(part.type) }
      end
      throw :stop,:constructor unless site(node)["return_type"]==type
      @needs.merge(%i[ordinary_new constant_identity fixed_definitions])
      type
    end

    def value(node,key)
      return "nil" if node==:nil
      throw :stop,:unknown unless node.respond_to?(:type)
      literal = ProductCallers::TYPES[node.type]
      return literal if literal
      throw :stop,:unknown unless Prism::CallNode === node
      made = constructor(node,key)
      return made if made
      throw :stop,:block if node.block
      throw :stop,:receiver unless node.receiver && !node.safe_navigation?
      type = reader(node.receiver,key)
      name = node.name.to_s
      entry = lookup(type.delete_prefix("::"),false,name)
      throw :stop,:dispatch unless entry && entry.last==0 && !entry[1]
      args = node.arguments&.arguments || []
      throw :stop,:arguments if args.any? { |n| Prism::SplatNode === n || Prism::KeywordHashNode === n }
      call = site(node)
      throw :stop,:dispatch unless call["receiver_type"]==type && call["method_decls"]==["::#{entry.first}##{name}"]
      actual = call.fetch("arguments",[]).map { |a| a["type"] }
      throw :stop,:arguments unless actual.size==args.size
      args.zip(actual).each do |arg,t|
        loc = arg.location
        pos = [loc.start_line,loc.start_character_column,loc.end_line,loc.end_character_column]
        rows = @nodes.select { |r| r.take(4)==pos }
        throw :stop,:arguments unless t&.match?(/\A::[A-Z]\w*\z/) && Graph.exact?(t) && rows.one? && rows.first[5]==t
      end
      result,used = @pins.invariant(entry.first,false,name)
      resolved = @pins.resolve(entry.first,false,name,args.size,actual)
      throw :stop,:contract unless result && resolved&.first==Set[result] && !used.empty? && call["return_type"]==result
      matches = used.any? do |_,_,_,sig|
        fn = RBS::Parser.parse_method_type(sig).type
        fn.required_positionals.size==args.size && fn.required_positionals.zip(actual).all? do |param,t|
          expected = param.type
          RBS::Types::ClassInstance === expected && expected.args.empty? &&
            @modules.dig(t.delete_prefix("::"),"objects")&.include?(expected.name.to_s.delete_prefix("::"))
        end
      end
      throw :stop,:arguments unless matches
      @needs.merge(%i[fixed_definitions rbs])
      @used.merge(used)
      result
    end

    def verify(key,row,document)
      path,line = row
      bodies = defs.fetch(key,[])
      throw :stop,:definition unless bodies.one? && @paths[bodies.first]==path && bodies.first.location.start_line==line
      flow = ExitSlice.analyze(bodies.first)
      throw :stop,:scope unless flow && !flow.returns.empty?
      @nodes = document.fetch(path,[])
      @calls = @scarp.dig(path,"calls") || []
      @needs,@products,@used = Set[:body_identity],{},Set.new
      types = flow.returns.map { |leaf| value(leaf,key) }.to_set
      types = Set["bool"] if types.subset?(Set["true","false","bool"]) && (types.size>1 || types.include?("bool"))
      throw :stop,:join unless types==(([row[5]]+row[6])-["bot"]).to_set
      types
    end

    def apply(model,exact,ordinary)
      strict = self.class.answers(exact.first)
      plain = self.class.answers(ordinary.first)
      keys = defs.keys.to_h { |k| [method_id(k),k] }
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      seeds = model.seeds.dup
      model.targets.each do |id|
        next unless id.start_with?("m:") && !model.missing.include?(id) && model.requirements.fetch(id).empty?
        status = catch(:stop) do
          throw :stop,:unknown_exit unless strict[id]
          throw :stop,:unstable unless strict[id]==plain[id]
          key = keys.fetch(id) { throw :stop,:definition }
          verify(key,strict[id],exact.last)
        end
        audit[id] = [!!strict[id],!!plain[id],Set === status ? :linked : status]
        next unless Set === status
        graph.rows[id] = graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        status.each { |t| graph.add(id,:checked_exit,literal: t,requires: @needs.to_a) }
        @products.each do |source,type|
          graph.add(source,:product,literal: type,requires: [:product]) unless graph.rows.key?(source)
          seeds[source] = type
          graph.add(id,:receiver_evidence,source: source)
        end
        contracts[id] = @used.to_a
      end
      copy = model.dup
      copy.instance_variable_set(:@seeds,seeds)
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
