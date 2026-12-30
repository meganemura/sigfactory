# frozen_string_literal: true

require_relative "chain_providers"

module Chain
  class ReviewedReceivers < ChainProviders
    def required_evidence = :reviewed_receiver
    def nominal_arms(ast)
      case ast
      when RBS::Types::Union
        ast.types.flat_map { |arm| nominal_arms(arm) }
      when RBS::Types::Optional
        nominal_arms(ast.type)+["nil"]
      when RBS::Types::Intersection
        classes = ast.types.grep(RBS::Types::ClassInstance)
        throw :invalid unless classes.one? && (ast.types-classes).all? { |t| RBS::Types::Interface===t }
        nominal_arms(classes.first)
      else
        throw :invalid unless Graph.exact?(ast.to_s)
        [ast.to_s]
      end
    end

    def nominal_types(proof)
      catch(:invalid) do
        proof.types.flat_map do |type|
          throw :invalid unless String===type && !type.match?(/\b(?:top|untyped|void|Object|BasicObject)\b/)
          nominal_arms(RBS::Parser.parse_type(type,require_eof:true))
        end.to_set
      end
    rescue RBS::ParsingError
      nil
    end

    def apply(model)
      reviews = model.prices.filter_map { |id,kind| id if kind==:review }
      @reviewed = model.replay(reviews,all:true).reject { |id,_| model.seeds.key?(id) || model.prices[id]==:review }
      super
    end

    def receiver_proof(id)
      return if id==@current
      proof = @reviewed[id]
      events[@current] << :review_lookup
      events[@current] << (@model.status[id] || :unindexed) unless proof
      events[@current] << :review_candidate if proof
      return unless proof && !proof.types.empty? && proof.decisions.size<=389
      types = nominal_types(proof)
      return if !types || types.empty?
      proof.with(types:types)
    end

    # Paying an intermediate slot gives no evidence for its class.
    # Carry the original review tokens and product dependencies instead.
    def retain_receiver(id,proof)
      @sources.merge(proof.products).merge(proof.decisions)
      @needs.merge(proof.assumptions)
      @needs << :reviewed_receiver
      events[@current] << (proof.decisions.empty? ? :grounded_read : :conditional_read)
    end

    def stored(node,ctx)
      events[@current] << :field_access
      super
    end

    def product(id)
      if @demand && (proof = receiver_proof(id))
        retain_receiver(id,proof)
        return proof.types.to_a
      end
      super
    end
  end
end
