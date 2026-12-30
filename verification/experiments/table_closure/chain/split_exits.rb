# frozen_string_literal: true

require_relative "active_bodies"
require_relative "ordered_slice"

module Chain
  class SplitExits < ActiveBodies::Returns
    include OrderedSlice::Reads
    def required_evidence = :split_exit

    def walk(node,ctx)
      return super unless Prism::CaseNode===node
      plain(node.predicate,ctx)
      paths = node.conditions.map do |arm|
        arm.conditions.each { |cond| plain(cond,ctx) }
        walk(arm.statements,ctx)
      end
      join(paths+[walk(node.else_clause,ctx)])
    end

    def summarize(body,key,host,eigen,depth)
      return super unless depth.zero?
      parts = ResponseRoute.nodes(body)
      throw :stop,:control if parts.any? { |n| n!=body && (ExitSlice::NEST+%i[retry_node redo_node ensure_node]).include?(n.type) }
      throw :stop,:reflection if parts.grep(Prism::CallNode).any? { |n| Requirements::REFLECTION.include?(n.name) }
      throw :stop,:parameter_return if body.parameters && ResponseRoute.nodes(body.parameters).any? { |n| Prism::ReturnNode===n }
      ctx = [key,host,eigen,depth,body]
      paths = walk(body.body,ctx)
      exit_terms((paths.returns+paths.tails).uniq,ctx)
    end

    def exit_terms(leaves,ctx)
      throw :stop,:single unless leaves.size>1
      events[@current] << :multiple
      known = false
      terms = leaves.flat_map do |leaf|
        snapshot = [@needs.dup,@sources.dup,@used.dup]
        outcome = catch(:stop) { value(leaf,ctx) }
        if Array===outcome && !outcome.empty? && outcome.all? { |t| complete?(t) }
          known ||= outcome.all? { |t| String===t }
          next outcome
        end
        @needs,@sources,@used = snapshot
        residual(leaf,ctx)
      end
      throw :stop,:no_anchor unless known
      terms.uniq
    end

  end

  module PricedProvider
    def provider_evidence = :split_exit

    def residual(call,ctx)
      throw :stop,:not_call unless Prism::CallNode===call && !call.block && !call.attribute_write? &&
        !call.safe_navigation? && !ExceptionResults::NONLOCAL.include?(call.name) && call.name!=:method_missing
      key,host,eigen = ctx
      receiver = call.receiver
      if Prism::ConstantReadNode===receiver || Prism::ConstantPathNode===receiver
        type = seed(receiver,key)
        throw :stop,:constant unless type&.start_with?("singleton(::")
        host,eigen = type.delete_prefix("singleton(::").delete_suffix(")"),true
      elsif receiver && !(Prism::SelfNode===receiver)
        terms = receiver_terms(receiver,ctx).uniq
        throw :stop,:receiver if terms.empty?
        hosts = terms.flat_map do |term|
          throw :stop,:receiver unless String===term
          names = case term
                  when "bool" then %w[TrueClass FalseClass]
                  when "true" then ["TrueClass"]
                  when "false" then ["FalseClass"]
                  when "nil" then ["NilClass"]
                  else [term.delete_prefix("::")]
                  end
          names.flat_map do |name|
            candidates = @hosts.fetch(name,[])
            throw :stop,:receiver if candidates.empty?
            candidates
          end
        end
        events[@current] << :bounded_hosts
        @needs << :host_coverage
        return hosts.uniq.flat_map { |h| bound(call,h,false) }
      end
      bound(call,host,eigen)
    end

    def bound(call,host,eigen)
      name = call.name.to_s
      owner,side,info = lookup(host,eigen,name)
      throw :stop,:lookup unless owner
      callee = ["::#{owner}",side,name]
      id = method_id(callee)
      throw :stop,:recursive if id==@current
      if info==0
        token = "external:"+JSON.generate([callee,nil])
      elsif Array===info && info[2]==name && info.first.to_s.start_with?("/runbox/gems/")
        pin = @pins.pinned_source(info.first)
        throw :stop,:pin unless Array===pin && bodies(pin.last).count { |k,d| k==callee && d.location.start_line==info[1] }==1
        token = "external:"+JSON.generate([callee,nil])
      elsif Array===info && info[2]==name && @model.prices[id]==:slot && id!=@current
        rows = @targets.fetch(id,[])
        throw :stop,:body unless rows.one? && rows.first.last==info.first && rows.first[1].location.start_line==info[1]
        token = id
      else
        throw :stop,:provider
      end
      @needs.merge([provider_evidence,:fixed_definitions])
      events[@current] << :priced_exit
      [OpaqueResults::Slot.new(token)]
    end

    def apply(model)
      copy = super
      prices = copy.prices.dup
      audit.each do |id,terms|
        next unless Array===terms
        terms.grep(OpaqueResults::Slot).map(&:id).grep(/^external:/).uniq.each do |token|
          next if prices[token]==:external
          raise "collision" if copy.graph.rows.key?(token) || prices.key?(token)
          copy.graph.add(token,:external,stop: :outside)
          prices[token] = :external
        end
      end
      copy.instance_variable_set(:@prices,prices)
      copy
    end
  end
  SplitExits.include PricedProvider
end
