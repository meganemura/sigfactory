# frozen_string_literal: true

module TypeFeedback
  module_function

  # A cell names the sole rejecting table, or nil for global support.
  def propagate(matrix, width)
    types = (0...matrix.size).to_a
    inputs = (0...matrix.first.size).to_a
    blocks = (0..width).to_a.combination(width).to_a
    loop do
      changed = false
      blocks.each do |block|
        changed = true if types.reject! { |t| inputs.none? { |h| !block.include?(matrix[t][h]) } }
        changed = true if inputs.reject! { |h| types.none? { |t| !block.include?(matrix[t][h]) } }
      end
      return [types, inputs] unless changed
    end
  end

  def measure(size)
    counts = Hash.new(0)
    [nil, 0, 1, 2].repeated_permutation(size * 3) do |cells|
      matrix = cells.each_slice(3).to_a
      real = matrix.each_index.select { |t| matrix[t].include?(nil) }
      valid = (0..2).select { |h| matrix.any? { |row| row[h].nil? } }
      types, inputs = propagate(matrix, 2)
      raise unless (real - types).empty? && (valid - inputs).empty?
      if real.empty?
        counts[:empty] += 1
        counts[:masked] += 1 unless types.empty?
      elsif real.size > 1
        counts[:alternative] += 1
      elsif types == real
        counts[:forward] += 1
      else
        counts[:extra] += 1
        counts[:feedback] += 1 if inputs != valid
        matrix.each_index do |t|
          matrix[t].each do |hole|
            next if hole.nil?
            counts[real.include?(t) ? :kept : :lost] += 1
          end
        end
      end
    end
    counts
  end
end

[2, 3].each { |n| p TypeFeedback.measure(n) } if $PROGRAM_NAME == __FILE__
