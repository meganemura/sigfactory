# frozen_string_literal: true

require_relative "store_bounds"
require_relative "chain_results"

module Chain
  class FamilyStores < ChainResults
    class Index < StoreBounds
      attr_reader :writes,:owners,:paths,:writers,:dynamic,:groups

      def unknown_writer(node,arg,tree)
        (@pending ||= []) << [node,arg,tree]
      end

      def index(root)
        super
        @groups = {}
        return self unless @pending
        # A splat in a direct class declaration can only create
        # instance writers in that family under the native macro.
        @pending.each do |call,arg,tree|
          found = nil
          if %i[attr_accessor attr_writer].include?(call.name) && !call.receiver &&
              Prism::SplatNode===arg && Prism::ConstantReadNode===arg.expression
            tree.statements.body.grep(Prism::ClassNode).each do |klass|
              next unless Prism::StatementsNode===klass.body
              klass.body.body.each_cons(2) do |assignment,macro|
                next unless macro.equal?(call) &&
                  Prism::ConstantWriteNode===assignment &&
                  assignment.name==arg.expression.name && Prism::ArrayNode===assignment.value
                name = klass.constant_path.slice.delete_prefix("::")
                next unless @modules.dig(name,"class") && lookup(name,true,call.name.to_s)==["Module",false,0]
                found = found ? :ambiguous : name
              end
            end
          end
          String===found ? @groups[found]=true : @dynamic=true
        end
        self
      end
    end

    def initialize(table,late)
      super
      @index = Index.new(table,late)
    end

    def index(root,pins)
      @index.index(root)
      super
    end

    def terminal_source?(key) = @index.usable?(@model,method_id(key))

    def assignment(node,key,host)
      throw :stop,:complex unless Prism::InstanceVariableWriteNode===node || Prism::InstanceVariableOrWriteNode===node
      body = @index.defs.fetch(key).first
      owner = key.first.delete_prefix("::")
      expected = ["/runbox/app/#{@index.paths.fetch(body)}",body.location.start_line,key.last]
      throw :stop,:definition unless lookup(owner,false,key.last)==[owner,false,expected]
      entries = @targets.fetch(method_id(key),[])
      throw :stop,:identity unless entries.one? && entries.first.last==expected.first
      d = entries.first[1]
      matches = ResponseRoute.nodes(d).select { |n| n.type==node.type && n.location.start_offset==node.location.start_offset }
      throw :stop,:identity unless matches.one?
      if key.last!="initialize" && Prism::StatementsNode===d.body && d.body.body.last.equal?(matches.first) &&
          terminal_source?(key)
        @needs << :terminal_assignment
        return product(method_id(key))
      end
      rhs = matches.first.value
      throw :stop,:reflection if ResponseRoute.nodes(d).grep(Prism::CallNode).any? { |c| Requirements::REFLECTION.include?(c.name) }
      values = value(rhs,[key,host,false,0,d])
      throw :stop,:empty if values.empty? || values.any? { |v| !complete?(v) }
      values
    end

    def collect(id)
      owner,field = id.delete_prefix("v:::").split("@",2)
      name = "@#{field}"
      hosts = @hosts.fetch(owner,[]).to_set
      throw :stop,:host if hosts.empty?
      throw :stop,:dynamic if @index.dynamic
      throw :stop,:writer if @index.writers.include?(name) || @index.groups.keys.any? { |k| hosts.intersect?(@hosts[k].to_set) }
      values,failures = [],[]
      @index.writes[name].each do |node|
        key = @index.owners[node]
        unless key
          failures << :scope
          next
        end
        klass = key.first.delete_prefix("::")
        unless @modules.key?(klass) && !@hosts[klass].empty?
          failures << :unloaded
          next
        end
        common = hosts & @hosts[klass].to_set
        events[id] << (common.empty? ? :disjoint : :overlap)
        common.each do |host|
          result = catch(:stop) { assignment(node,key,host) }
          if Array===result
            events[id] << :bounded
            values.concat(result)
          else
            failures << result
          end
        end
      end
      events[id].concat(failures)
      throw :stop,failures.first unless failures.empty?
      throw :stop,:absent if values.empty?
      (values+["nil"]).uniq
    end

    def apply(model)
      @model,@events = model,{}
      graph = Graph.new
      graph.rows.merge!(model.graph.rows)
      prices = model.prices.dup
      model.targets.grep(/^v:/).each do |id|
        next if model.missing.include?(id) || !model.requirements.fetch(id).empty?
        @current,@steps,@sources,@used = id,0,Set.new,Set.new
        @needs = Set[:family_stores,:all_stores,:reviewed_storage,:field_identity,:fixed_definitions,:host_coverage]
        events[id] = []
        status = catch(:stop) { collect(id) }
        audit[id] = status
        next unless Array===status
        graph.rows[id] = graph.rows.fetch(id,[]).select { |e| e.kind==:gate }
        gate = "review:storage:#{id}"
        prices[gate] = :review
        graph.add(gate,:review,stop: :outside) unless graph.rows.key?(gate)
        graph.add(id,:gate,source:gate)
        status.each { |term| link(graph,id,term) }
        @sources.each { |src| graph.add(id,:receiver_evidence,source:src) }
        contracts[id] = @used.to_a
      end
      copy = model.dup
      copy.instance_variable_set(:@graph,graph)
      copy.instance_variable_set(:@prices,prices)
      copy.instance_variable_set(:@requirements,nil)
      copy
    end
  end
end
