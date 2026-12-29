# frozen_string_literal: true

require_relative "score_provenance"

module Chain
  class SymbolicResults
    def initialize(row,paid)
      @graph,_,extra,fees = row
      @memo = paid.to_h do |key|
        kind = extra.include?(key) ? :contract : :slot
        [key,fees.include?(key) ? Set.new : Set[[kind,key]]]
      end
    end

    def terms(id)
      @memo[id] ||= @graph.rows.fetch(id).each_with_index.each_with_object(Set.new) do |(edge,j),out|
        raise "unresolved input" if edge.stop || edge.message
        next if edge.kind == :gate
        if edge.requires.include?(:free_result)
          out << [:result,id,j]
        elsif edge.source
          out.merge(terms(edge.source))
        elsif Graph.exact?(edge.literal)
          out << [:literal,edge.literal]
        else
          out << [:opaque,id,j]
        end
      end
    end

    def self.kind(terms)
      return :unknown if terms.empty? || terms.any? { |t| t.first == :opaque }
      return :result if terms.any? { |t| t.first == :result }
      literals,symbols = terms.partition { |t| t.first == :literal }
      return :literal if symbols.empty?
      return :join if symbols.size > 1
      return symbols.first.first if literals.empty?
      literals == [[:literal,"nil"]] ? :nullable : :mixed
    end

    def self.report(data,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      sources = Hash.new { |h,k| h[k] = Set.new }
      paid_keys = nil
      base,followers, = PaidLimits.measure(data,nil) { |keys| paid_keys = keys }
      data.each_with_index do |row,i|
        paid = paid_keys.filter_map { |app,key| key if i == app }.to_set
        model = new(row,paid)
        (base | followers).each do |app,id|
          next unless i == app
          tokens = model.terms(id)
          groups[kind(tokens)] << [i,id]
          tokens.each { |t| sources[[i,*t]] << [i,id] unless t.first == :literal }
          yield i,id,tokens if block_given?
        end
      end
      masks = CohortCurve.masks(base | followers,projects)
      groups.each { |kind,ids| p [kind,CohortCurve.counts(ids,masks),(ids & base).size] }
      sources.group_by { |key,_| key[1] }.each { |kind,rows| p [kind,rows.size,rows.map { _1.last.size }.max] }
    end
  end
end
