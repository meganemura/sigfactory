require "/tmp/h4/ctl3.rb"; load "/tmp/h3/seed.rb"
Rails.application.env_config["action_dispatch.show_exceptions"] = :none
ActionMailer::Base.delivery_method = :test; ActionMailer::Base.default_url_options = { host: "x" }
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
C.each_with_index { |(s, v, r), i| r.each { |m, p, q, h|
  a = ActionDispatch::Integration::Session.new(Rails.application); a.host! "localhost"
  begin; tp.enable { a.public_send(m, "/j#{i}#{p}", params: q || {}, headers: h || {}) }
  k = a.response.status; puts "J#{i} #{m}#{p}: #{k} #{a.response.body[/<h[12][^>]*>(.*?)</m,1]}" if k == 500
  rescue Exception => e; puts "J#{i} #{m}#{p}!! #{e.class} #{e.message[0,90].tr("\n"," ")}" unless ActiveRecord::RecordNotFound === e || ActionController::ParameterMissing===e; end
  c = a.controller or next
  if (mod = "J#{i}Helper".safe_constantize) then vc = c.view_context; mod.instance_methods(false).each { |x| next unless mod.instance_method(x).arity == 0; tp.enable { vc.public_send(x) rescue puts("J#{i} #{x} raised #{$!.class}") } } end
  c.view_assigns.each { |k, x| SEEN["J#{i}V"]["@#{k}"] |= [sh(x)] } rescue nil } }
W.each { |c, ms| next unless c =~ /J\d+/; key = SEEN.key?(c) ? c : "#{c[/J\d+/]}V"
  ms.each { |n, t| o = SEEN[key][n]; next if o.empty? && SEEN[key].empty?
    puts "#{c.sub("Controller","").ljust(5)} #{n.ljust(8)} #{t[0,70].ljust(50)} | #{o.join("  ")[0,150]}" unless ENV["T"] && t =~ /untyped|void/ } }
