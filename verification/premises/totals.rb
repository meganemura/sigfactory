# Input columns are application check count and outstanding library check count.
ARGF.each_line do |line|
  counts = line.split
  abort "Expected two nonnegative counts" unless counts.size == 2 && counts.all? { |n| /\A\d+\z/.match?(n) }
  total = counts.sum(&:to_i)
  puts "Open #{total}, above target #{[total - 20, 0].max}"
end
