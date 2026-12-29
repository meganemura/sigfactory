# frozen_string_literal: true

require_relative "external_boundary"

class FinderPopulation < ExternalBoundary
  def closure(scalar: false)
    table = @finite.dup
    loop do
      n = table.size
      @rows.each do |id, edges|
        next if table.key?(id)
        values = edges.map do |e|
          @calls.key?(e) ? lookup(@calls[e], scalar) : edge_domain(e, table, :ordinary)
        end
        table[id] = values.flatten.uniq unless values.include?(nil)
      end
      return table if n == table.size
    end
  end

  def audit(c)
    tables = { base: @finite, finder: closure, scalar: closure(scalar: true) }
    full = @base | self.class.core.keys | %i[other1 other2]
    tables.each do |trial, table|
      c[[trial, :forward]] += table.values.count(&:one?)
      c[[trial, :finite_multi]] += table.values.count { |xs| xs.size > 1 }
    end
    %i[direct copy all].each do |mode|
      demands(mode).each do |id, names|
        excluded = ["::Array", "nil"].reject { |v| names.subset?(self.class.core.fetch(v)) }
        raise unless (full - excluded).size > 1
        tables.each do |trial, table|
          values = table.fetch(id, full)
          result = values - excluded
          if mode == :direct && trial == :finder
            arrays = values - (excluded & ["::Array"])
            c[:array_empty] += 1 if arrays.empty?
            c[:array_single] += 1 if arrays.one?
            c[:array_gain] += 1 if arrays.one? && values.size > 1
          end
          key = [trial, mode]
          c[key + [:empty]] += 1 if result.empty?
          c[key + [:fixed]] += 1 if result.one?
          next unless values.size > 1 && table.key?(id) && !names.empty?
          c[key + [:demanded]] += 1
          next unless result.one?
          c[key + [:gain]] += 1
          next unless mode == :all && trial == :finder
          c[[:exclusion, values - result]] += 1
          c[[:kind, id[0]]] += 1
          c[:one_input] += 1 if @rows.fetch(id).one?
          yield id, values, names if block_given?
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  raise unless ARGV.size == 4
  counts = Hash.new(0)
  ARGV.each { |root| FinderPopulation.new(Input.read(root)).audit(counts) }
  p counts
end
