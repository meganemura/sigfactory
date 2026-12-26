root = Dir.pwd; $LOAD_PATH.unshift("#{root}/lib", "#{root}/test")
require "minitest"; Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"
G = "<% raise TypeError if @x %>\n"
# text => names that may be redefined
V = "app/views/orders/"
F = {
  "two lines" => ["#{V}two_lines.rb.erb", "@job.extend Loud,\n  <%= @name %>\n"],
  "backslash" => ["#{V}backslash.rb.erb", "@job.extend \\\n  <%= @name %>\n"],
  "half inside" => ["#{V}half_inside.rb.erb", "class Order\n  include Lo<%= 'u' %>ud\nend\n"],
  "half inside ext" => ["#{V}half_inside_ext.rb.erb", "class Order\n  extend Lo<%= 'u' %>ud\nend\n"],
  "rescue" => ["#{V}rescue.rb.erb", "class Order\n  include <%= @n %> rescue nil\nend\n"],
  "if" => ["#{V}if.rb.erb", "class Order\n  include <%= @n %> if true\nend\n"],
  "scoped" => ["#{V}scoped.rb.erb", "class Order\n  include <%= @n %>::Loud\nend\n"],
  "front scoped" => ["#{V}front_scoped.rb.erb", "class Order\n  include Sp::<%= @n %>\nend\n"],
  "word before" => ["#{V}word_before.rb.erb", "class Order\n  public include <%= @n %>\nend\n"],
  "brace" => ["#{V}brace.rb.erb", "Order.class_eval { include <%= @n %> }\n"],
  "private_class" => ["#{V}private_class.rb.erb", "class Order; include <%= @n %>; end\n"],
  "comment behind" => ["#{V}comment_behind.rb.erb", "class Order\n  include <%= @n %> # the module\nend\n"],
  "comment words" => ["#{V}comment_words.rb.erb", "class Order\n  include <%= @n %> <%# aa bb %> \nend\n"],
  "space paren" => ["#{V}space_paren.rb.erb", "@job.extend (<%= @n %>)\n"],
  "paren string" => ["#{V}paren_string.rb.erb", "@job.extend(pick(\")(\"), <%= @n %>)\n"],
  "paren char" => ["#{V}paren_char.rb.erb", "@job.extend(pick(?(), <%= @n %>)\n"],
  "newline paren" => ["#{V}newline_paren.rb.erb", "@job.extend(\n  <%= @n %>\n)\n"],
  "newline dot" => ["#{V}newline_dot.rb.erb", "@job\n  .extend(<%= @n %>)\n"],
  "newline after dot" => ["#{V}newline_after_dot.rb.erb", "@job.\n  extend(<%= @n %>)\n"],
  "safe" => ["#{V}safe.rb.erb", "@job&.extend(<%= @n %>)\n"],
  "colons" => ["#{V}colons.rb.erb", "@job::extend(<%= @n %>)\n"],
  "new class" => ["#{V}new_class.rb.erb", "Order = Class.new(<%= @n %>)\n"],
  "class cut two lines" => ["#{V}class_cut_two_lines.rb.erb", "class Order <\n  <%= @n %>\nend\n"],
  "class in module" => ["#{V}class_in_module.rb.erb", "module A; class Order < <%= @n %>; end; end\n"],
  "class name cut half" => ["#{V}class_name_cut_half.rb.erb", "class Ord<%= 'er' %> < Thread\nend\n"],
  "class name cut" => ["#{V}class_name_cut.rb.erb", "class <%= 'Order' %> < Thread\nend\n"],
  "send" => ["#{V}send.rb.erb", "@job.send(:extend, <%= @n %>)\n"],
  "send2" => ["#{V}send2.rb.erb", "@job.public_send :extend, <%= @n %>\n"],
  "method" => ["#{V}method.rb.erb", "@job.method(:extend).call(<%= @n %>)\n"],
  "amp" => ["#{V}amp.rb.erb", "[<%= @n %>].each(&@job.method(:extend))\n"],
  "mixer cut" => ["#{V}mixer_cut.rb.erb", "@job.ext<%= 'end' %>(Loud)\n"],
  "mixer whole" => ["#{V}mixer_whole.rb.erb", "@job.<%= 'extend' %>(Loud)\n"],
  "mixer both" => ["#{V}mixer_both.rb.erb", "@job.<%= 'extend' %>(<%= @n %>)\n"],
  "send cut" => ["#{V}send_cut.rb.erb", "@job.send(:<%= 'extend' %>, Loud)\n"],
  "loop" => ["#{V}loop.rb.erb", "class Order\n<% %w[Loud].each do |n| %>\n  include <%= n %>\n<% end %>\nend\n"],
  "plain cond" => ["#{V}plain_cond.rb.erb", "class Order\n  include <% if @a %>Loud<% end %>\nend\n"],
  "tag then word" => ["#{V}tag_then_word.rb.erb", "class Order\n  include <%= @n %>, Comparable\nend\n"],
  "tag then lit" => ["#{V}tag_then_lit.rb.erb", "class Order\n  include <%= @n %>Mixin\nend\n"],
  "all in helper" => ["#{V}all_in_helper.rb.erb", "<%= @line %>\n"],
  "trim" => ["#{V}trim.rb.erb", "class Order\n  include <%=- @n -%>\nend\n"],
  "raw" => ["#{V}raw.rb.erb", "class Order\n  include <%== @n %>\nend\n"],
  "prepend" => ["#{V}prepend.rb.erb", "class Order\n  prepend <%= @n %>\nend\n"],
  "self." => ["#{V}self.rb.erb", "class Order\n  self.extend <%= @n %>\nend\n"],
  "bind" => ["#{V}bind.rb.erb", "Kernel.instance_method(:extend).bind_call(@job, <%= @n %>)\n"],
  "const" => ["#{V}const.rb.erb", "@job.extend(Object.const_get(\"<%= @n %>\"))\n"],
  "string" => ["#{V}string.rb.erb", "@job.extend(\"<%= @n %>\".constantize)\n"],
  "nested" => ["#{V}nested.rb.erb", "@job.extend(Object.const_get(\"<%= @n %>\").itself)\n"],
  "outer paren" => ["#{V}outer_paren.rb.erb", "@job.extend(pick(a(<%= @n %>)))\n"],
  "refine" => ["#{V}refine.rb.erb", "module Ref\n  refine(Order) { import_methods <%= @n %> }\nend\n"],
  "refine half" => ["#{V}refine_half.rb.erb", "module Ref\n  refine(Order) { import_methods Lo<%= @n %>ud }\nend\n"],
  "define_method" => ["#{V}define_method.rb.erb", "Order.define_method(:shout, <%= @n %>.instance_method(:shout))\n"],
  "upper word" => ["#{V}upper_word.rb.erb", "class Order\n  include <%= @n %> \\\n   , Aa\nend\n"],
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
