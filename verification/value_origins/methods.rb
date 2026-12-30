# Reads rows with names of a real application. Keep them private; print only totals in public.
require "json"
load File.join(__dir__, "kinds.rb")
lib = $rows.select { |r| cls(r).start_with?("library: read") }
puts "library read total #{lib.size}; all #{$rows.size}"
lib.group_by { |r| r[:name].sub(/::Sigfactory::RouteParameters::\w+/, "::ActionController::Parameters") }.sort_by { |_, v| -v.size }.first((ENV["N"]||90).to_i).each { |n, v| puts "%4d %3d  %s  %s | %s" % [v.size, v.map { [_1[:app],_1[:path], _1[:at]] }.uniq.size, n, v.map { _1[:app][0,2] }.tally.map { _1.join }.join(" "), v.map{_1[:src]}.uniq.first(2).map{_1.to_s[0, 60]}.join(" ## ")] }
