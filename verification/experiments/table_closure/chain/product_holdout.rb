# frozen_string_literal: true

require_relative "product_chains" unless defined?(Chain::ProductChains)

module Chain
  module ProductHoldout
    def self.arms(type)
      case type
      when RBS::Types::Union then type.types.flat_map { |t| arms(t) }
      when RBS::Types::Optional then arms(type.type) + ["nil"]
      else [type.to_s]
      end
    end

    def self.normalize(values)
      names = values.flat_map { |s| arms(RBS::Parser.parse_type(s,require_eof: true)) }.to_set
      names.subtract(%w[true false]) if names.include?("bool")
      names
    end

    def self.check(scan,row,inv,sites)
      ids = row.first.rows.filter_map do |id,edges|
        next unless ProductBaseline.category(inv[id]) == :product
        id if edges.any? { |e| e.stop == :receiver || e.requires.include?(:free_result) }
      end.to_set
      masked = inv.merge(ids.to_h { |id| [id,[:untyped,nil]] })
      model = scan.apply_paths(row,masked,sites)
      # Validation only. No type decisions and no credit in the score.
      proofs = model.replay(model.prices.select { |_,v| v == :review }.keys)
      states = ids.filter_map do |id|
        next unless scan.proofs_used.key?(id) && proofs[id]
        raise "held-out product leaked" if proofs[id].products.intersect?(ids)
        actual = normalize(proofs[id].types)
        expected = normalize([inv.fetch(id)[1]])
        if actual == expected then :equal
        elsif actual.subset?(expected) then :narrower
        elsif expected.subset?(actual) then :wider
        else :different
        end
      rescue RBS::ParsingError
        :unparsed
      end
      {masked: ids.size, rewritten: scan.proofs_used.size, comparisons: states.tally}
    end
  end
end
