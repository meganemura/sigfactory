require "/tmp/h4/ctl2.rb"; load "/tmp/h3/seed.rb"
W = Hash.new { |h, k| h[k] = {} }
Dir["sig/sigfactory/**/*.rbs"].each { |f| c = nil; File.readlines(f).each { |l|
  c = $1 if l =~ /^\s*(?:class|module) (?:::)?(\S+)/
  W[c][$1] = $2.sub("() ?{ (?) -> untyped } -> ","") if c && l =~ /def ([\w?]+): (.*)/
  W[c][$1] = $2 if c && l =~ /(@\w+): (.*)/ } }
SEEN = Hash.new { |h, k| h[k] = Hash.new { |a, b| a[b] = [] } }
def sh(v) = "#{v.class}:#{v.inspect.to_s[0, 24].tr("\n", " ")}"
tp = TracePoint.new(:return) { |t| c = t.defined_class; n = c&.name
  if n =~ /\AJ\d+/ then SEEN[n][t.method_id.to_s] |= [sh(t.return_value)]
    t.self.instance_variables.each { |v| x = t.self.instance_variable_get(v); SEEN[n][v.to_s] |= [sh(x)] if W[n].key?(v.to_s) } end }
K.each_with_index { |(s, x), i| begin; tp.enable { eval(x) }; rescue Exception => e; puts "J#{i}!! #{e.class} #{e.message[0,120].tr("\n"," ")}"; end }
W.each { |c, ms| next unless c =~ /\AJ\d+/; key = c
  ms.each { |n, t| o = SEEN[key][n]; next if o.empty? && SEEN[key].empty?
    puts "#{c.sub("Controller","").ljust(5)} #{n.ljust(8)} #{t[0,70].ljust(50)} | #{o.join("  ")[0,150]}" unless ENV["T"] && t =~ /untyped|void/ } }
