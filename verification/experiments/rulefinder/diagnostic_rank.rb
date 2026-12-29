# frozen_string_literal: true

require_relative "residual"

def diagnostic(reason)
  case reason
  when / is untyped because the result of .* is untyped \(the def at /m then :result
  when / is untyped because the receiver .* is untyped \(the def at /m then :receiver
  when / is untyped because the mutable array is untyped / then :array
  when /\Athe value written at .* is untyped \(first unknown:/ then :first_write
  when /\Athe value written at .* is untyped/ then :write
  when /\Athe value passed at .* is untyped/ then :passed
  when /\A(?:the value its body ends with|a value it returns).* is untyped/m then :exit
  else :other
  end
end

if __FILE__ == $PROGRAM_NAME
  totals = Hash.new { |h, key| h[key] = [0, 0, 0, 0] }
  labels = Hash.new { |h, k| h[k] = Set.new }
  rank_slots(ARGV, graph_class: Residual) do |g, pool, unknown, app|
    next unless unknown
    code = { "codetriage" => "ct", "writebook" => "wb", "lobsters" => "lo", "campfire" => "cf" }.fetch(app)
    rows = Hash.new { |h, k| h[k] = [] }
    inventory(File.join(ARGV[1], "#{code}.jsonl")) { |id, row| rows[id] << row.fetch("reason") }
    g.partition(pool).each do |stage, ids|
      ids.each do |id|
        reasons = rows.fetch(id)
        kinds = reasons.map { diagnostic(_1) }.uniq
        kind = kinds.one? ? kinds.first : :mixed
        totals[[id.first, kind]][stage == :residual ? 3 : stage] += 1
        next unless kind == :result
        reasons.each do |reason|
          label = reason[/because the result of `([^`]+)` on line \d+ is untyped/, 1]
          labels[label] << [app, id]
        end
      end
    end
  end
  p totals
  p [labels.size, labels[nil].size, labels.values.map(&:size).max]
end
