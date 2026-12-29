# frozen_string_literal: true

require_relative "expression_flow"

module Chain
  class CallShapes < ExpressionFlow
    # Counterfactual only. A native entry does not certify the implementation.
    RETURNS = { ["Array","compact",0] => "Array", ["Array","join",0] => "String",
                ["Array","join",1] => "String", ["String","+",1] => "String",
                ["String","<<",1] => "String" }.freeze

    def edge(target,kind,key,expr,requires = [])
      previous = @current_expr
      @current_expr = expr
      super
    ensure
      @current_expr = previous
    end

    def receiver_request(recv,key,name)
      request = super
      call = @current_expr
      nodes = []
      request.last.reverse_each do |message|
        call = @values.fetch(call) while substitute?(call)
        break unless call.is_a?(Prism::CallNode) && call.name.to_s == message
        nodes.unshift(call)
        call = call.receiver
      end
      @sites ||= {}.compare_by_identity
      @sites[request] = nodes if nodes.size == request.last.size
      request
    end

    def self.arity(call)
      return unless call && !call.safe_navigation? && !call.attribute_write? && !call.block
      args = call.arguments&.arguments || []
      return if args.any? { |arg| %i[splat_node forwarding_arguments_node keyword_hash_node].include?(arg.type) }
      args.size
    end

    def self.advance(classes,name,call,modules)
      classes.map do |klass|
        key = [klass,name,arity(call)]
        next :unknown unless RETURNS.key?(key)
        next :unknown unless modules.dig(klass,"objects")&.first == klass && modules.dig(klass,"methods",name) == 0
        RETURNS.fetch(key)
      end.to_set
    end

    def call_sites(request)
      @sites&.fetch(request,nil)
    end

    def self.sensitivity(project,row,run,scan)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      graph,ids,_,fees = row
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        gates = graph.rows.fetch(id,[]).filter_map { |e| e.source if fees.include?(e.source) }
        next if gates.empty?
        requests = run[5].fetch(id,[])
        mapped = requests.each_with_index.flat_map { |r,i| PathPrice.keys(id,i,r,false) }
        paths = requests.flat_map do |req|
          values = scan.flow(req)
          req.last.map.with_index do |name,j|
            step = ReceiverFlow.steps([[name]],modules,values).first
            values = advance(values,name,scan.call_sites(req)&.at(j),modules)
            step
          end
        end
        (gates - mapped).each { paths << [Set[:unknown],Set[:unknown]] }
        [ReceiverFlow.status(paths),paths]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  p runs.each_with_index.flat_map { |run,i| run[5].values.flatten(1).map { |r| !!scans[i].call_sites(r) } }.tally
  groups = pairs.map.with_index { |pair,i| Chain::CallShapes.sensitivity(pair.last,data[i],runs[i],scans[i]) }
  Chain::ReceiverFlow.report(groups)
end
