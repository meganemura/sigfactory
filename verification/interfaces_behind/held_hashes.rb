require "tmpdir"
A="class Desk\n  def initialize\n    @held = {}\n  end\n  def at(id) = @held[id]\nend\n"
W="Hash.new { |_, k| k.title }"
def go(set) = "class Go\n  def go\n    one = Desk.new\n    #{set}\n    one.at(Note.new)\n  end\nend\n"
FORMS={
"right"=>A+go("1"),
"definer"=>A+go("Desk.define_method(:swap) { @held = #{W} }\n    one.swap"),
"definer_on_one"=>A+go("one.define_singleton_method(:swap) { @held = #{W} }\n    one.swap"),
"writer_far"=>A+go("Desk.attr_writer(:held)\n    one.held = #{W}"),
"writer_sent"=>A+go("Desk.send(:attr_writer, :held)\n    one.held = #{W}"),
"writer_sent_words"=>A+go("Desk.public_send(\"attr_accessor\", \"held\")\n    one.held = #{W}"),
"block_const"=>A+"class Kept\n  FILL = proc { @held = #{W} }\nend\n"+go("Desk.class_eval { one.instance_eval(&Kept::FILL) }"),
"block_local"=>A+go("fill = proc { @held = #{W} }\n    one.instance_eval(&fill)"),
"def_on_one"=>A+go("def one.swap = @held = #{W}\n    one.swap"),
"own_iterator"=>A.sub("  def at","  def set(&work) = instance_exec(&work)\n  def at")+go("one.set { @held = #{W} }"),
"stored_block"=>A.sub("  def at","  def set(&work)\n    @work = work\n    instance_exec(&@work)\n  end\n  def at")+go("one.set { @held = #{W} }"),
"bound_method"=>A+"module Way\n  def fill = @held = #{W}\nend\n"+go("Way.instance_method(:fill).bind_call(one)"),
"made_below"=>A+go("one = Class.new(Desk) { def initialize = @held = #{W} }.new"),
"named_below"=>A+"Low = Class.new(Desk)\nclass Low\n  def initialize = @held = #{W}\nend\n"+go("one = Low.new"),
"named_below_path"=>A+"module Far\n  Base = Desk\nend\nclass Low < Far::Base\n  def initialize = @held = #{W}\nend\n"+go("one = Low.new"),
"singleton_far"=>"class Desk\n  @held = {}\n  def self.at(id) = @held[id]\nend\nclass Go\n  def Desk.fill = @held = #{W}\n  def go\n    Desk.fill\n    Desk.at(Note.new)\n  end\nend\n",
"singleton_class_far"=>"class Desk\n  @held = {}\n  def self.at(id) = @held[id]\nend\nclass Go\n  class << Desk\n    def fill = @held = #{W}\n  end\n  def go\n    Desk.fill\n    Desk.at(Note.new)\n  end\nend\n",
"two_of_a_name"=>"module Far\n  class Desk\n    attr_reader :at\n  end\nend\n"+A+go("1"),
"marshal"=>A+go("one = Struct.new(:x).new(one).x"),
"reopened_name"=>A+"class Desk::Low\n  class << (ONE = Desk.new)\n    def swap = @held = #{W}\n  end\nend\n"+go("one = Desk::Low::ONE\n    one.swap"),
}.transform_values{|t| [t]}
T="class Note\n  def title = \"a\"\nend\nSEEN = Class.new { def self.on(x) = x }\n"
N=ENV["ONLY"]; TEXT=T+FORMS.fetch(N)[0] if N
if $0==__FILE__ then FORMS.each{|n,(t)| File.write(File.join(Dir.tmpdir, "one_n.rb"),T+t+"p Go.new.go\n"); puts "real #{n}: #{`ruby -W0 #{File.join(Dir.tmpdir, "one_n.rb")} 2>&1`.lines.first&.chomp&.slice(0,110)}"} end
