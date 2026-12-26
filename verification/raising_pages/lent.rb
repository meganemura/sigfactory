root = Dir.pwd; $LOAD_PATH.unshift("#{root}/lib", "#{root}/test")
require "minitest"; Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"
G = "<% raise TypeError if @x %>\n"
# text => names that may be redefined
V = "app/views/orders/"
F = {
 "half name, no raise" => ["#{V}l.rb.erb", "Order.define_method(:rai<%= 's' %>e) { |*| 1 }\n"],
 "extend" => ["#{V}a.html.erb", "#{G}<% @job.extend(Loud) %>"],
 "extend cut" => ["#{V}b.html.erb", "#{G}<% @job.extend( %>\n<% Loud) %>"],
 "extend unnamed" => ["#{V}c.html.erb", "#{G}<% @job.extend(@mod) %>"],
 "send" => ["#{V}d.html.erb", "#{G}<% @job.send(:extend, Loud) %>"],
 "method object" => ["#{V}e.html.erb", "#{G}<%= Loud.each(&@job.method(:extend)) %>"],
 "in text" => ["#{V}f.rb.erb", "#{G}class Order\n  include <%= 'Loud' %>\n  include Loud\nend\n"],
 "in text cut" => ["#{V}g.rb.erb", "#{G}<%= '@job' %>.extend(Loud)\n"],
 "in text cut 2" => ["#{V}h.rb.erb", "#{G}@job.extend(<%= 'Loud' %>)\n"],
 "in text cut 3" => ["#{V}h2.rb.erb", "#{G}@job.extend(Lo<%= 'ud' %>)\n"],
 "class" => ["#{V}i.html.erb", "#{G}<% class Order < Thread; end %>"],
 "class text" => ["#{V}j.rb.erb", "#{G}class Order < Thread\nend\n"],
 "class text cut" => ["#{V}k.rb.erb", "#{G}class Order < <%= 'Thread' %>\nend\n"],
 "class text cut name" => ["#{V}k2.rb.erb", "#{G}class <%= 'Order' %> < Thread\nend\n"],
 "const" => ["#{V}m.html.erb", "#{G}<% Object.const_set(@a, Thread) %>"],
 "const text" => ["#{V}n.rb.erb", "#{G}Order = Class.new(Thread)\n"],
 "const text cut" => ["#{V}o.rb.erb", "#{G}<%= 'Order' %> = Class.new(Thread)\n"],
 "eval" => ["#{V}p.html.erb", "#{G}<% eval(@code) %>"],
 "eval text" => ["#{V}q.rb.erb", "#{G}eval(@code)\n"],
 "words" => ["#{V}r.html.erb", "#{G}<p>We extend the class Order include all</p>"],
}
LOOSE = F.transform_values { |p, t, w| [p.sub("app/views/orders", "lib/pages"), t, w] }.transform_keys { "lib: #{_1}" }
Dir.mktmpdir do |dir|
  Shop.copy(dir, database: true)
  put = ->(p, t) { FileUtils.mkdir_p(File.dirname("#{dir}/#{p}")); File.write("#{dir}/#{p}", t) }
  F.each_value { |p, t, _| put[p, t] }
  s, _, err = Shop.sigfactory(dir, "facts"); abort err unless s == 0
  facts = Sigfactory::Facts.load("#{dir}/#{Sigfactory::Workspace::FACTS}")
  F.each_value { |p, _| File.delete("#{dir}/#{p}") }
  empty = Sigfactory::Workspace.new(dir); puts "none: #{Sigfactory::Raises.free(empty.names_beside([], facts))}"
  sig = ->(ws, texts) { l = Sigfactory::Raises.lines(texts); [Sigfactory::Raises.lent(ws.by_own_names(texts), facts.namespaces.to_set(&:name))&.to_a, l.open, l.loose.to_a.sort, l.parents.transform_values(&:to_a), Sigfactory::Raises.free(texts)] }
  base = sig[empty, empty.names_beside([], facts)]
  [F, F.transform_values { |p, t| [p.sub("app/views/orders", "lib/pages"), t] }].each do |forms| forms.each do |name, (p, t)|
    put[p, t]
    ws = Sigfactory::Workspace.new(dir)
    d = ->(x) { x.zip(base).map { |a, b| a == b ? "-" : a.is_a?(Array) && b.is_a?(Array) ? (a - b).inspect + (b - a).inspect : a.is_a?(Hash) ? (a.to_a - b.to_a).inspect : a.inspect }.join(" ; ") }
    now = d[sig[ws, ws.names_beside([], facts)]]; was = d[sig[ws, ws.other_texts([])]]
    puts "#{p[0, 3]} #{name}\n    now #{now}\n    was #{was}"
    File.delete("#{dir}/#{p}")
  end end
end
