require_relative 'source_guard'
base={'a.rb'=>"module Demo; def x; end; end",'b.rb'=>"class DemoTest < ActionView::TestCase; include Demo; end"}
check=->(ss){SourceGuard.check(ss,"Demo",["DemoTest"])}
raise unless check.call(base)==:candidate
['module Demo; def hacked;end; end','class DemoTest;end','Demo.module_eval {}','module ::Demo; end','AliasDemo = Demo','Demo = Module.new','Object.const_get(:Demo)','Object.const_set("Demo",Module.new)','class << Demo; end','class Elsewhere; include Demo;end','class Outer; module Demo;end;end','class DemoTest < ActionView::TestCase; end','def Demo.x; end','class ::DemoTest;end','module Demo'].each do |text|
 raise text if check.call(base.merge('c.rb'=>text))==:candidate
end
raise if check.call(base.merge('b.rb'=>'class DemoTest < ActionView::TestCase; def x; include Demo; end; end'))==:candidate
puts 'source tests passed'
