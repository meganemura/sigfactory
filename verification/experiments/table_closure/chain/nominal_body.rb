# frozen_string_literal: true

require_relative "nominal_contracts"

module Chain
  class NominalBody < NominalContracts
    attr_reader :body_types, :body_added

    def index_writes(tree)
      @stores = Hash.new { |h,k| h[k] = [] }
      @writers = Set.new
      @dynamic = Set.new
      defs.each do |key,ds|
        ds.each do |d|
          if ResponseRoute.nodes(d).grep(Prism::CallNode).any? { |c| %i[eval instance_eval class_eval binding instance_variable_set remove_instance_variable].include?(c.name) }
            @dynamic << key.first
          end
        end
      end
      ResponseRoute.nodes(tree).each do |n|
        if n.type.to_s.start_with?("instance_variable_") && !n.is_a?(Prism::InstanceVariableReadNode)
          @stores[n.name] << n
        elsif Prism::CallNode === n && %i[attr_writer attr_accessor instance_variable_set remove_instance_variable].include?(n.name)
          n.arguments&.arguments&.each do |arg|
            @writers << arg.unescaped.delete_prefix("@") if arg.respond_to?(:unescaped)
          end
        end
      end
    end

    def evaluate(n)
      case n
      when nil then Set["nil"]
      when Prism::StatementsNode then evaluate(n.body.last)
      when Prism::ParenthesesNode then evaluate(n.body)
      when Prism::ElseNode then evaluate(n.statements)
      when Prism::IfNode then evaluate(n.statements) | evaluate(n.subsequent)
      when Prism::UnlessNode then evaluate(n.statements) | evaluate(n.else_clause)
      when Prism::CaseNode
        n.conditions.reduce(evaluate(n.else_clause)) { |set,arm| set | evaluate(arm.statements) }
      when Prism::ReturnNode
        args = n.arguments&.arguments || []
        throw :unknown if args.size > 1
        evaluate(args.first)
      when Prism::LocalVariableReadNode
        write = @locals[n.name]
        throw :unknown unless write && write.location.end_offset <= n.location.start_offset && n.depth.zero?
        evaluate(write.value)
      when Prism::LocalVariableWriteNode
        evaluate(n.value)
      when Prism::InstanceVariableOrWriteNode
        throw :unknown if @dynamic.include?(@key.first) || @key[1]
        throw :unknown unless @stores[n.name] == [n] && !@writers.include?(n.name.to_s.delete_prefix("@"))
        @needs << :all_stores << :field_identity
        evaluate(n.value)
      else
        type = seed(n,@key)
        if Graph.exact?(type)
          @needs << :fixed_definitions unless LITERALS.key?(n.type)
          return Set[type]
        end
        values,used = contract(n,@key,@rbs) if @rbs
        throw :unknown unless values
        @signatures |= used
        @needs << :fixed_definitions << :rbs
        values
      end
    end

    def inline_block?(_node) = false

    def dominating_locals(body,writes)
      locals = writes.filter_map do |name,list|
        [name,list.first] if list.one? && Prism::LocalVariableWriteNode === list.first && body.body.include?(list.first)
      end.to_h
      body.body.each do |branch|
        arms = case branch
               when Prism::IfNode
                 next unless Prism::ElseNode === branch.subsequent
                 [branch.statements,branch.subsequent.statements]
               when Prism::UnlessNode
                 [branch.statements,branch.else_clause&.statements]
               when Prism::CaseNode
                 branch.conditions.map(&:statements) + [branch.else_clause&.statements]
               else next
               end
        tails = arms.map { |arm| arm&.body&.last }
        next unless tails.all? { |w| Prism::LocalVariableWriteNode === w && w.depth.zero? }
        first = tails.first
        next unless writes[first.name].to_set == tails.to_set
        # Each arm ends in the same binding. Its value is the branch
        # result and is available only after the entire branch completes.
        locals[first.name] = first.copy(location: branch.location,value: branch)
      end
      locals
    end

    def exits(d,key,rbs = nil)
      return unless Prism::StatementsNode === d.body
      nodes = ResponseRoute.nodes(d)
      return if nodes.any? do |n|
        (n != d && %i[def_node class_node module_node singleton_class_node lambda_node
          ensure_node rescue_node retry_node break_node redo_node].include?(n.type)) ||
          (Prism::BlockNode === n && !inline_block?(n)) ||
          (Prism::CallNode === n && %i[binding eval local_variable_set instance_variable_set].include?(n.name))
      end
      @key,@rbs = key,rbs
      @rebound = Set.new
      @needs = Set[:body_identity,:ordinary_control]
      @signatures = []
      writes = nodes.select { |n| n.type.to_s.match?(/local_variable_.*(write|target)/) }.group_by(&:name)
      @locals = dominating_locals(d.body,writes)
      catch(:unknown) do
        values = nodes.grep(Prism::ReturnNode).reduce(evaluate(d.body)) { |set,r| set | evaluate(r) }
        values = Set["bool"] if values.size > 1 && values.subset?(Set["true","false","bool"])
        values
      end
    end

    def apply(row,tree,locations,rbs)
      graph,*rest = super
      @body_types = {}
      @body_added = {}
      index_writes(tree)
      defs.each do |key,ds|
        next if !ds.one? || key.last == "initialize"
        id = method_id(key)
        edges = graph.rows.fetch(id,[])
        next unless edges.any?(&:stop) && edges.all? { |e| e.kind == :return }
        values = exits(ds.first,key,rbs)
        next unless values
        body_types[id] = values
        next unless values.one?
        body_added[id] = values.first
        contracts[id] = @signatures unless @signatures.empty?
        graph.rows[id] = [Edge.new(:return,nil,values.first,nil,@needs.to_a,nil)]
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
    scans << Chain::NominalBody.new(table,audit.named)
    Chain::CaseStrings.extend_row(row,tree)
  end
  trial = data.map.with_index do |row,i|
    scans[i].apply(row,Prism.parse(Input.read(inputs[i].first)).value,Chain::NominalBody.locations(inputs[i].first),Chain::FixedContracts.load(inputs[i].first,inputs[i].last))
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
    results = graph.close.slice(*(scan.body_added.keys | scan.contracts.keys | scan.added.keys | scan.returns.keys | bound))
    p app: i, verified: scan.verified.size, candidates: scan.arguments.rows.size,
      audit: results.map { |id,a| status,type = labels[id]; status == :typed ? (type == a.type ? :equal : :different) : status }.tally
  end
end
