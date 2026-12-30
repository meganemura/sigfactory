# Reads rows with names of a real application. Keep them private; print only totals in public.
require "json"
$rows = ARGV.flat_map { |f| a=f[%r{([^/]+)/[^/]+\z},1]; File.foreach(f).map { JSON.parse(_1, symbolize_names: true).merge(app: a) } }
def cls(r)
  return "#{r[:what] || "?"}" unless r[:what] == "method"
  return "app method" if r[:own] && r[:call] && !(r[:call][:method_decls]||[]).empty?
  t = r[:recv_type].to_s; c = r[:call]
  return "no call row" unless c
  if (c[:method_decls]||[]).empty?
    return "nilable receiver, method missing on nil" if t =~ /\| nil\)?\z|\?\z/
    return "method missing (#{c[:kind]})"
  end
  return "library: nothing reads" if r[:dropped]
  return "interface method" if r[:name].start_with?("::Sigfactory::_")
  "library: " + (c[:return_type].to_s == "untyped" ? "read" : "read, rt=#{c[:return_type].to_s[0,30]}")
end
if __FILE__ == $0
h = $rows.group_by { cls(_1) }
h.sort_by { -_2.size }.first(40).each { |k, v| puts "%5d %4d sites  %s  %s" % [v.size, v.map { |r| [r[:app], r[:path], r[:at], r[:src]] }.uniq.size, k, v.map { _1[:app] }.tally] }
end
