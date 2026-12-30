# frozen_string_literal: true

require_relative "exception_results"
require "json"

module Chain
  # An external decision bounds every normal return of the implementation
  # for this app, across receivers and arguments. Never dispatch on it.
  class ProviderResults < ExceptionResults
    attr_reader :proposals

    def eligible?(id)
      super
      true
    end

    def required_evidence = :provider_bound

    def invoke(host,eigen,node,depth)
      msg = node.name.to_s
      entry = lookup(host,eigen,msg)
      return super unless entry && !@demand && !node.attribute_write? &&
        !node.block && !Requirements::REFLECTION.include?(node.name) &&
        !%i[send public_send __send__ method_missing initialize new].include?(node.name)
      owner,side,info = entry
      if info==0
        throw :stop,:nonreturning if owner=="Kernel" && NONLOCAL.include?(node.name)
        # Prefer a verified zero-argument contract when available.
        return super if !node.arguments && @pins.resolve(owner,side,msg,0,receiver:eigen ? nil : "::#{host}",intermediate:false)
        kind = :native_provider
      elsif Array===info && info[2]==msg && info.first.to_s.start_with?("/runbox/gems/")
        pin = @pins.pinned_source(info.first)
        return super unless Array===pin
        matches = bodies(pin.last).count { |k,d| k==["::#{owner}",side,msg] && d.location.start_line==info[1] }
        return super unless matches==1
        kind = :pinned_gem_body
      else
        return super
      end
      token = "external:" + JSON.generate([["::#{owner}",side,msg],nil])
      throw :stop,:collision if @model.prices.key?(token) && @model.prices[token]!=:external
      events[@current] << kind
      @needs.merge([kind,:fixed_definitions,:external_coverage,:provider_bound])
      [Slot.new(token)]
    end

    def provider_ids(terms) = terms.grep(Slot).map(&:id).grep(/^external:/).uniq

    def contract_only? = false

    def proof(id)
      terms = super
      ids = provider_ids(terms)
      throw :stop,:no_bound if ids.empty? && !contract_only?
      proposals[id] = ids
      terms
    end

    # Drop singleton proposals to a fixed point. A rejected row cannot
    # supply the second use of a different new decision.
    def self.shared(rows,prices)
      active = rows.dup
      loop do
        uses = active.values.flatten.tally
        break unless active.reject! { |_,ids| ids.any? { |k| !prices.key?(k) && uses.fetch(k)<2 } }
      end
      active
    end

    def apply(model)
      @proposals = {}
      copy = super
      active = self.class.shared(proposals,model.prices)
      (proposals.keys-active.keys).each do |id|
        audit[id] = :single_use
        contracts.delete(id)
        if model.graph.rows.key?(id)
          copy.graph.rows[id] = model.graph.rows.fetch(id)
        else
          copy.graph.rows.delete(id)
        end
      end
      prices = model.prices.dup
      active.values.flatten.uniq.each do |k|
        next if prices.key?(k)
        raise "provider collision" if copy.graph.rows.key?(k)
        prices[k] = :external
        copy.graph.add(k,:external,stop: :outside)
      end
      copy.instance_variable_set(:@prices,prices)
      copy
    end
  end
end
