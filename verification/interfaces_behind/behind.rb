require "tmpdir"
T="class Note\n  def title = \"a\"\nend\n"
UP="class Up\n  def show(one) = one\nend\nclass Low < Up\n  def show(one) = one.title.upcase\nend\n"
OBJ="def show(one) = one\nclass Low\n  def show(one) = one.title.upcase\nend\n"
MOD="module Way\n  def show(one) = one\nend\nclass Low\n  include Way\n  def show(one) = one.title.upcase\nend\n"
# name => [text, whether Ruby runs Go.new.go]
FORMS0={
"right_refused"=>[UP+"class Go\n  def go = Low.new.show(1)\nend\n"],
"right_refused_object"=>[OBJ+"class Go\n  def go = Low.new.show(1)\nend\n"],
"right_refused_module"=>[MOD+"class Go\n  def go = Low.new.show(1)\nend\n"],
"right_taken"=>[UP+"class Go\n  def go = Low.new.show(Note.new)\nend\n"],
"removed"=>[UP+"class Go\n  def go\n    Low.remove_method(:show)\n    Low.new.show(1)\n  end\nend\n"],
"removed_send"=>[UP+"class Go\n  def go\n    Low.send(:remove_method, :show)\n    Low.new.show(1)\n  end\nend\n"],
"removed_body"=>[UP+"class Go\n  def go\n    Low.class_eval { remove_method :show }\n    Low.new.show(1)\n  end\nend\n"],
"removed_object"=>[OBJ+"class Go\n  def go\n    Low.remove_method(:show)\n    Low.new.show(1)\n  end\nend\n"],
"union"=>[UP+"class Go\n  def pick(flag) = flag ? Up.new : Low.new\n  def go = pick(true).show(1)\nend\n"],
"moved_self"=>[OBJ.sub("class Low\n","class Box\n  def run(&work) = instance_exec(&work)\nend\nclass Low\n  def build = Box.new.run { show(1) }\n")+"class Go\n  def go = Low.new.build\nend\n"],
"moved_eval"=>[OBJ.sub("class Low\n","class Low\n  def build = Object.new.instance_eval { show(1) }\n")+"class Go\n  def go = Low.new.build\nend\n"],
"refined"=>[UP+"module Fine\n  refine Low do\n    def show(one) = one\n  end\nend\nusing Fine\nclass Go\n  def go = Low.new.show(1)\nend\n"],
"on_object"=>[UP+"class Go\n  def go\n    low = Low.new\n    def low.show(one) = one\n    low.show(1)\n  end\nend\n"],
"module_ahead_of_one"=>[MOD+"class Go\n  def go\n    low = Low.new\n    low.singleton_class.prepend(Way)\n    low.show(1)\n  end\nend\n"],
"module_ahead_below"=>["module Way\n  def show(one) = one\nend\nclass Low\n  def show(one) = one.title.upcase\nend\nclass Deep < Low\n  include Way\nend\nclass Low\n  include Way\nend\nclass Go\n  def low = Deep.new\n  def go = low.show(1)\nend\n"],
"module_ahead_below_typed"=>["module Way\n  def show(one) = one\nend\nclass Low\n  def show(one) = one.title.upcase\n  def turn = show(1)\nend\nclass Deep < Low\n  include Way\nend\nclass Low\n  include Way\nend\nclass Go\n  def go = Deep.new.turn\nend\n"],
"below_own"=>[UP+"class Low\n  def turn = show(1)\nend\nclass Deep < Low\n  def show(one) = one\nend\nclass Go\n  def go = Deep.new.turn\nend\n"],
"below_alias"=>[UP+"class Up\n  alias view show\nend\nclass Low\n  def turn = show(1)\nend\nclass Deep < Low\n  alias show view\nend\nclass Go\n  def go = Deep.new.turn\nend\n"],
"extended_one"=>[MOD+"class Low\n  def turn = show(1)\nend\nclass Go\n  def go = Low.new.extend(Way.dup).turn\nend\n"],
"singleton_object"=>["def show(one) = one\nclass Low\n  def self.show(one) = one.title.upcase\nend\nclass Go\n  def go\n    Low.singleton_class.remove_method(:show)\n    Low.send(:show, 1)\n  end\nend\n"],
"singleton_below"=>["class Up\n  def self.show(one) = one\nend\nclass Low < Up\n  def self.show(one) = one.title.upcase\n  def self.turn = show(1)\nend\nclass Deep < Low\n  define_singleton_method(:show, Up.method(:show).unbind.bind(self))\nend\nclass Go\n  def go = Deep.turn\nend\n"],
"object_reopened_late"=>[OBJ+"class Low\n  def turn = show(1)\nend\nclass Deep < Low\n  define_method(:show, Object.instance_method(:show))\nend\nclass Go\n  def go = Deep.new.turn\nend\n"],
}
FORMS=FORMS0.transform_values { |(t)| ["$one = 1\n" + t.gsub("show(1)", "show($one)").gsub(":show, 1", ":show, $one")] }
N=ENV["ONLY"]; TEXT=T+FORMS.fetch(N)[0] if N
if $0==__FILE__ then FORMS.each{|n,(t)| File.write(File.join(Dir.tmpdir, "one_o.rb"),T+t+"p Go.new.go\n"); puts "real #{n}: #{`ruby -W0 #{File.join(Dir.tmpdir, "one_o.rb")} 2>&1`.lines.first&.chomp&.slice(0,110)}"} end
