# Reads rows with names of a real application. Keep them private; print only totals in public.
# Totals: origins of untyped places, split by whether the receiver is known.
require "json"
load File.join(__dir__, "kinds.rb")
def group(r)
  k = cls(r)
  case k
  when /\Alibrary: read, rt=/ then "library, checker knows part of it"
  when "library: read" then "A signature lacking: result read"
  when "library: nothing reads" then "A signature lacking: value dropped"
  when "interface method" then "interface (_Needs) method"
  when /nilable/ then "nil refused, rest has the method"
  when /method missing|no call row/ then "other refused or unread call"
  else k end
end
puts "%-42s %6s %6s %s" % %w[origin places sites apps]
$rows.group_by { group(_1) }.sort_by { -_2.size }.each { |k, v| puts "%-42s %6d %6d %s" % [k, v.size, v.map { |r| [r[:app], r[:path], r[:at], r[:src]] }.uniq.size, v.map { _1[:app] }.tally.sort.to_h] }
puts "total #{$rows.size}"
