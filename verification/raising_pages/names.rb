root = Dir.pwd; $LOAD_PATH.unshift("#{root}/lib", "#{root}/test")
require "minitest"; Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"
G = "<% raise TypeError if @x %>\n"
# text => names that may be redefined
V = "app/views/orders/"
F = {
 "tags apart" => ["#{V}a.html.erb", "#{G}<% Order.class_eval do %>\n<% def raise(*) = 1 %>\n<% end %>", %w[raise]],
 "def across tags" => ["#{V}b.html.erb", "#{G}<% def raise(*) %>\n<p>x</p>\n<% end %>", %w[raise]],
 "output tag" => ["#{V}c.html.erb", "#{G}<%= Order.define_method(:raise) { |*| 1 } %>", %w[raise]],
 "raw output" => ["#{V}d.html.erb", "#{G}<%== Order.define_method(:raise) { |*| 1 } %>", %w[raise]],
 "trimmed" => ["#{V}e.html.erb", "#{G}<%- Order.define_method(:raise) { |*| 1 } -%>", %w[raise]],
 "attribute" => ["#{V}f.html.erb", "#{G}<a href='<%= Order.define_method(:raise) { |*| 1 } %>'>it isn't</a>", %w[raise]],
 "ruby in text" => ["#{V}g.rb.erb", "#{G}class Order\n  def raise(*) = 1\nend\n", %w[raise]],
 "ruby in text cut" => ["#{V}h.rb.erb", "#{G}class <%= 'Order' %>\n  def raise(*) = 1\nend\n", %w[raise]],
 "ruby in text cut in def" => ["#{V}i.rb.erb", "#{G}class Order\n  def raise(<%= '*' %>) = 1\nend\n", %w[raise]],
 "ruby in text define" => ["#{V}j.rb.erb", "#{G}<%= 'Order' %>.define_method(:raise) { |*| 1 }\n", %w[raise]],
 "ruby in text name cut" => ["#{V}k.rb.erb", "#{G}Order.define_method(:<%= 'raise' %>) { |*| 1 }\n", %w[raise]],
 "ruby in text half name" => ["#{V}l.rb.erb", "#{G}Order.define_method(:rai<%= 's' %>e) { |*| 1 }\n", %w[raise]],
 "ruby in text alias" => ["#{V}m.rb.erb", "#{G}class Order\n  alias <%= 'raise' %> kept\nend\n", %w[raise]],
 "ruby in text alias plain" => ["#{V}m2.rb.erb", "#{G}class Order\n  <%= 1 %>\n  alias raise kept\nend\n", %w[raise]],
 "ruby in text attr" => ["#{V}m3.rb.erb", "#{G}class Order\n  attr_reader <%= ':a,' %> :raise\nend\n", %w[raise]],
 "literal tag" => ["#{V}n.rb.erb", "#{G}<%% Order.define_method(:raise) { |*| 1 } %>\n", %w[raise]],
 "comment tag" => ["#{V}o.html.erb", "#{G}<%# Order.define_method(:raise) { |*| 1 } %>\n", []],
 "string in tag" => ["#{V}p.html.erb", "#{G}<% eval('def Order.raise(*) = 1') %>", %w[raise]],
 "words" => ["#{V}q.html.erb", "#{G}<p>To raise a flag, fail well.</p>", []],
 "word alone" => ["#{V}r.html.erb", "#{G}<b class=\"raise\">raise</b>", []],
 "symbol in tag" => ["#{V}s.html.erb", "#{G}<%= Order.attr_accessor(*%i[raise]) %>", %w[raise]],
 "heredoc in tag" => ["#{V}t.html.erb", "#{G}<% Order.class_eval(<<~X)\n def raise(*) = 1\nX\n%>", %w[raise]],
 "text variant" => ["#{V}u.html+phone.erb", "#{G}<% Order.define_method(:raise) { |*| 1 } %>", %w[raise]],
 "builder" => ["#{V}v.xml.builder", "raise if @x\nOrder.define_method(:raise) { |*| 1 }\n", %w[raise]],
 "ruby handler" => ["#{V}w.html.ruby", "raise if @x\nOrder.define_method(:raise) { |*| 1 }\n''", %w[raise]],
 "broken page" => ["#{V}x.html.erb", "#{G}<% Order.define_method(:raise) { |*| 1 %>\n<% if %>", %w[raise]],
 "page of odd bytes" => ["#{V}y.html.erb", "<%# encoding: ascii-8bit %>#{G}<% Order.define_method(:raise) { |*| 1 } %>", %w[raise]],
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
  F.merge(LOOSE).each do |name, (p, t, w)|
    put[p, t]
    ws = Sigfactory::Workspace.new(dir)
    now = %w[raise fail] - Sigfactory::Raises.free(ws.names_beside([], facts))
    was = %w[raise fail] - Sigfactory::Raises.free(ws.other_texts([]))
    code = facts.templates.find { _1.path == p }&.code
    verdict = (w - now).any? ? "MISSED" : (now - w).any? ? "extra" : "ok"
    puts "#{verdict.ljust(7)} #{name}: now #{now} was #{was} compiled #{!!code}"
    File.delete("#{dir}/#{p}")
  end
end
