# frozen_string_literal: true

# From the candidate checkout run bundle exec ruby PATH/record_hosts/plain.rb.
# Exit 2 means incomplete measurement, 1 means a hole, 3 means lost precision.
require "open3"

ops = %w[extend prepend include]
targets = %w[answer forward]
suites = {
  "caller" => ops.product(%w[none direct alias alias_method]),
  "direct" => ops.product(%w[read forward]),
  "inherited" => ops.product(%w[Base Child Sibling]),
  "super_alias" => %w[none include prepend].product(targets),
  "super_direct" => %w[none include prepend].product(targets)
}
expected = {}
files = suites.map do |suite, pairs|
  pairs.each do |op, target|
    # Base shares its signature with Child. Only Sibling has its own control.
    control = op == "none" || %w[none Sibling].include?(target)
    %w[steep scarp].each do |checker|
      expected[[checker, "#{suite}_cases/#{op} #{target}"]] = control
    end
  end
  File.join(__dir__, "#{suite}_cases.rb")
end
command = [RbConfig.ruby, "bin/probe", "-j", "3", "--checker", "steep,scarp", *files]
output, status = Open3.capture2e(*command)
puts output
rows = {}
output.each_line do |line|
  match = line.match(%r{\A(HOLE|ok|error|untyped)\s+(\S+)\s+record_hosts/([^:]+): (.*)})
  next unless match

  verdict, checker, name, detail = match.captures
  (rows[[checker, name]] ||= []) << [verdict, detail]
end
bad = (expected.keys | rows.keys).reject { |key| expected.key?(key) && rows.fetch(key, []).size == 1 }
unless bad.empty?
  warn "Missing, unexpected or duplicated rows: #{bad.inspect}"
  exit 2
end
counts = rows.values.map { _1.first.first }.tally
lost = expected.select do |key, control|
  control && rows.fetch(key).first.first == "untyped"
end
puts "Rows #{rows.size}, verdicts #{counts.inspect}, untyped controls #{lost.keys.inspect}"
exit 2 if counts.key?("error") || ![0, 1].include?(status.exitstatus)
exit 1 if counts.key?("HOLE")
exit 2 unless status.success?
exit 3 unless lost.empty?
