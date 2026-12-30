# frozen_string_literal: true

require_relative "product_generated"
require_relative "writer_packets"
require_relative "entry_packets"

module Chain
  class GeneratedReceivers < ProductGenerated
    NEEDS = %i[product generated_rbs rbs fixed_definitions].freeze
    attr_reader :premises

    def load_product(root,pins)
      @rbs,@premises = pins,{}
      read_generated(root)
    end

    # A generic collection can be erased for dispatch only. Keep the
    # original return types on the evidence node, never a value edge.
    def resolve(entry,call,log)
      return unless entry && !call.block && !call.attribute_write? &&
        call.name!=:method_missing && !Requirements::REFLECTION.include?(call.name)
      owner,side,info = entry
      key = [owner,side,call.name.to_s]
      log << :checked
      types = contracts[key]
      return unless types && !types.empty?
      log << :declared
      return unless Array===info && info[2]==key.last && info.first.to_s.start_with?("/runbox/gems/")
      return unless Array===@rbs.pinned_source(info.first)
      log << :pinned
      args,kw = contract_arguments(call)
      return unless args && kw.empty?
      actual = args.map { |arg| LITERALS[arg.type] }
      return if actual.include?(nil)
      matches = @rbs.select(types,args.size,actual,intermediate: :signatures)
      return unless matches && matches.all? do |m|
        m.type_params.empty? && m.type.trailing_positionals.empty? &&
          m.type.required_positionals.map { |p| p.type.to_s }==actual &&
          ProductBaseline.category([:typed,m.to_s])==:product
      end
      heads,used = @rbs.select(matches,args.size,actual,intermediate: :dispatch)
      return unless heads && !heads.empty? && heads.all? { |h| Graph.exact?(h) || %w[::Array ::Hash ::Set ::Proc].include?(h) }
      token = "generated:" + JSON.generate([key,used])
      premises[token] = matches.map { |m| m.type.return_type.to_s }.uniq.join(" | ")
      log << :verified
      [token,heads.to_a,used.map { |s| [*key,s] }]
    end

    module Common
      attr_accessor :registry
      def screened?(id)
        @model.graph.rows.fetch(id,[]).any? { |e| e.stop==:receiver }
      end

      def apply(model,*args)
        copy = super
        seeds = copy.seeds.dup
        copy.graph.rows.values.flatten.filter_map(&:source).uniq.each do |token|
          next unless registry.premises.key?(token) && !seeds.key?(token)
          seeds[token] = registry.premises.fetch(token)
          copy.graph.add(token,:product,literal:seeds[token],requires:NEEDS)
        end
        copy.instance_variable_set(:@seeds,seeds)
        copy.instance_variable_set(:@requirements,nil)
        copy
      end
    end

    module Intermediate
      include Common
      def invoke(host,eigen,node,depth)
        if @demand.equal?(node)
          entry = lookup(host,eigen,node.name.to_s)
          result = registry.resolve(entry,node,events.fetch(@current))
          if result
            token,heads,sigs = result
            @needs.merge(NEEDS)
            @sources << token
            @used.merge(sigs)
            return heads
          end
        end
        super
      end
    end

    class Returns < ChainResults
      include Intermediate
      def eligible?(id)
        super
        screened?(id)
      end
      def required_evidence = :generated_rbs
    end

    class Fields < WriterPackets
      include Intermediate
      def collect(id)
        throw :stop,:outside unless screened?(id)
        result = super
        throw :stop,:unused unless @needs.include?(:generated_rbs)
        result
      end
    end

    class Inputs < EntryPackets
      include Common
      def collect(id)
        throw :blocked,:outside unless screened?(id)
        result = super
        throw :blocked,:unused unless result.any? { |e| e.kind==:receiver_evidence && registry.premises.key?(e.source) }
        result
      end

      def from_call(node,scope,edges)
        return super if node.block || node.attribute_write? || node.safe_navigation? || node.name==:new
        trial = []
        hosts,side = receiver_set(node,scope,trial)
        return super if hosts.empty?
        all = hosts.map { |h| registry.resolve(lookup(h,side,node.name.to_s),node,@trace) }
        return super unless all.all?
        edges.concat(trial)
        @evidence.merge(NEEDS)
        charge(node,scope,edges)
        all.flat_map do |token,heads,_|
          edges << Edge.new(:receiver_evidence,token,nil,nil,NEEDS,nil)
          heads.flat_map { |h| known_hosts(h) }
        end.uniq
      end
    end
  end
end
