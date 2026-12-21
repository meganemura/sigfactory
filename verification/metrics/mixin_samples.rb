# frozen_string_literal: true

module MixinSamples
  module_function

  def tuple?(data, size)
    data.is_a?(Array) && data.size == size && data.all? { |v| v.is_a?(Integer) && v >= 0 }
  end

  # One pre-partitioned site. Never drop stale, unresolved or repeated rows.
  def status(key, count, target, rows)
    return :invalid unless tuple?(key, 3) && tuple?(target, 2) && count.is_a?(Integer) && count >= 0
    return :invalid unless rows.is_a?(Array) && rows.all? do |row|
      tuple?(row, 6) || tuple?(row, 4)
    end
    return :stale if rows.any? { |row| row.take(3) != key }
    return :incomplete unless count == rows.size && rows.each_with_index.all? { |row, i| row[3] == i }
    return :unobserved if rows.empty?
    return :conflict if rows.any? { |row| row.size == 6 && row.last(2) != target }
    return :unknown if rows.any? { |row| row.size == 4 }

    :observed
  end
end
