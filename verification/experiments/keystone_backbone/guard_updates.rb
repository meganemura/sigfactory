# frozen_string_literal: true

require_relative "guard_projection"

module GuardUpdates
  module_function

  TOTAL = GuardProjection::TABLES.select { |edges| edges.map(&:first).uniq.size == 2 }.freeze

  def paths(fibers, updates)
    fibers.zip(updates).flat_map do |rows, edges|
      rows.product(edges).filter_map { |(x, t), (u, y)| [x, t, y] if x == u }
    end.uniq
  end

  def labels(paths, left, right)
    paths.filter_map { |x, t, y| t if left.include?([x, t]) && right.include?([y, t]) }.uniq.sort
  end

  def composable?(real, broad)
    starts = real.map(&:first).uniq
    ends = real.map(&:last).uniq
    broad.all? do |x, y|
      left = starts.include?(x) ? [x] : starts
      right = ends.include?(y) ? [y] : ends
      (left.product(right) - real).empty?
    end
  end

  def measure(mode)
    counts = Hash.new(0)
    all = GuardProjection::PAIRS
    tables = GuardProjection::TABLES
    updates = mode == :identity ? [GuardProjection::CHECK] : TOTAL
    tables.product(updates).each do |rows, edges|
      box = GuardProjection.rectangle(rows)
      real = paths([rows], [edges])
      broad = paths([box], [edges])
      pre = tables.select { |g| labels(real, g, all) == labels(broad, g, all) }
      post = tables.select { |g| labels(real, all, g) == labels(broad, all, g) }
      pre.product(mode == :stale ? pre : post).each do |left, right|
        exact = labels(real, left, right)
        possible = labels(broad, left, right)
        independent = labels(real, left, all) & labels(real, all, right)
        raise unless (exact - possible).empty?
        counts[:split_extra] += 1 if exact.size == 1 && independent.size == 2
        counts[:masked] += 1 if exact.empty? && possible.any?
        status = if exact.empty?
                   :empty
                 elsif exact.size == 2
                   :alternative
                 elsif possible.size == 1
                   :forward
                 else
                   :extra
                 end
        counts[status] += 1
        next unless status == :extra
        (all - edges).each do |edge|
          widened = paths([rows], [edges + [edge]])
          lost = labels(widened, left, right).size == 2
          t = 1 - exact.first
          raise unless lost == ((rows & left).include?([edge.first, t]) && right.include?([edge.last, t]))
          counts[lost ? :lost : :kept] += 1
        end
      end
    end
    counts
  end
end

%i[identity stale timed].each { |mode| p [mode, GuardUpdates.measure(mode)] } if $PROGRAM_NAME == __FILE__
