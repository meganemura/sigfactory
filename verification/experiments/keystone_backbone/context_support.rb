# frozen_string_literal: true

module ContextSupport
  module_function

  # After restricting the three states, each transition is a table
  # on (type, hidden input). Bits 0,1 encode String and 2,3 Integer.
  def types(mask)
    (mask & 3 == 0 ? 0 : 1) | (mask & 12 == 0 ? 0 : 2)
  end

  def propagate(a, b)
    loop do
      t = types(a) & types(b)
      h = (a | (a >> 2)) & (b | (b >> 2)) & 3
      allowed = (t.odd? ? h : 0) | (t >= 2 ? h << 2 : 0)
      return t if (a & allowed) == a && (b & allowed) == b
      a &= allowed
      b &= allowed
    end
  end

  def measure
    counts = Hash.new(0)
    (0..15).to_a.repeated_permutation(2) do |a, b|
      exact = types(a & b)
      local = propagate(a, b)
      raise unless (exact & local) == exact
      if exact.zero?
        counts[:empty] += 1
        counts[:masked] += 1 unless local.zero?
      elsif exact == 3
        counts[:alternative] += 1
      elsif local == exact
        counts[:forward] += 1
      else
        counts[:extra] += 1
        [a, b].each_with_index do |mask, i|
          [1, 2, 4, 8].each do |bit|
            next unless (mask & bit).zero?
            other = i.zero? ? b : a
            lost = types((mask | bit) & other) == 3
            counts[lost ? :lost : :kept] += 1
          end
        end
      end
    end
    counts
  end
end

p ContextSupport.measure if $PROGRAM_NAME == __FILE__
