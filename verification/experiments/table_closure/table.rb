# frozen_string_literal: true

# Reduce compare.rb output without publishing method identities.
checks = File.readlines(ARGV.shift).filter_map do |line|
  next unless line =~ /^(\S+) (\d+)\/\d+ dispatch names (\d+) sites (\d+)$/

  [$1, [$2, $3, $4].map(&:to_i)]
end.to_h
apps = %w[writebook campfire codetriage lobsters]
abort "Supply comparison logs in order: #{apps.join(' ')}" unless ARGV.size == apps.size
data = apps.zip(ARGV).map do |app, path|
  rows = File.readlines(path).grep(/^#{app}-.*\.rbs /).map do |line|
    variant, *fields = line.split
    raise "Incomplete run" unless fields.size == 9
    a, ledger, b, absent, called, seen, wrong, new_seen, new_wrong = fields.map { Integer(_1) }
    raise "Inconsistent counts" unless new_seen <= b && b <= ledger && ledger + absent <= a &&
                                       new_seen <= seen && seen <= called && called <= a && new_wrong <= wrong
    [variant.delete_prefix("#{app}-").delete_suffix(".rbs"), [a, b, seen, new_seen, wrong]]
  end
  raise "Missing or duplicate variants" unless rows.to_h.size == 16 && rows.size == 16
  rows.to_h
end
puts "| Extra premises | #{apps.join(' | ')} | Total A/B | Seen A/B | Wrong A | Reviews |"
puts "|---|---:|---:|---:|---:|---:|---:|---:|---:|"
%w[bool str int dispatch].then do |keys|
  (0..4).each do |n|
    keys.combination(n) do |enabled|
      dispatch = enabled.include?("dispatch")
      label = enabled.empty? ? "none" : enabled.join(" + ")
      rows = data.map { _1.fetch("#{(enabled - ['dispatch']).join('+')}-#{dispatch}") }
      a, b, seen, new_seen, wrong = rows.transpose.map(&:sum)
      reviews = apps.zip(rows).sum do |app, row|
        counts = checks.fetch("#{app}-#{(enabled - ['dispatch']).join('+')}-#{dispatch}")
        raise "Different proof and comparison runs" unless counts.first == row.first

        counts.sum
      end
      puts "| #{label} | #{rows.map { _1.first(2).join('/') }.join(' | ')} | #{a}/#{b} | #{seen}/#{new_seen} | #{wrong} | #{reviews} |"
    end
  end
end
