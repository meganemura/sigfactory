require_relative 'view_guard'
decl="::ActionView::Helpers::Sample#render_label"
good=->(n){[decl,["() -> String"],:public]}
other=->(n){["::Override#render_label",["() -> String"],:public]}
check=lambda do |expect,expr,host=good,resolution=decl|
  source="module Example\n def badge(x)\n #{expr}\n end\nend"
  actual=ViewGuard.check(source,'Example',[good,host]){|n|resolution}
  raise "#{expr}: #{actual} != #{expect}" unless actual==expect
end
check.call(:candidate,"render_label")
check.call(:candidate,"if x; render_label; else; 'na'; end")
check.call(:dispatch,"render_label",other)
check.call(:dispatch,"render_label",->(n){[decl,['() -> Integer'],:public]})
check.call(:dispatch,"render_label",->(n){[decl,['() -> String'],:private]})
check.call(:dispatch,"render_label",->(n){nil})
check.call(:shape,"x.new(context: self)")
check.call(:shape,"@state")
check.call(:shape,"super")
check.call(:shape,"x.each { render_label }")
check.call(:dynamic,"public_send(:render_label)")
check.call(:unresolved,"render_label",good,nil)
check.call(:unresolved,"render_label",good,"::Example::_View#render_label")
check.call(:shadow,"badge(x)")
check.call(:declarations,"x; end; include Other; def extra; x")
check.call(:syntax,"(")
puts "guard cases passed"
