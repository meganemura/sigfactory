# frozen_string_literal: true

# Each check changes what an instance variable of a small object reads (A), or
# which body answers a call on it (B), by one entry of the interpreter, and
# prints "label: ok" when the effect is observed. C does the same through a gem.
# writers.md has the row of each label.
#
# `fresh` gives a class whose initialize writes @x = 1, whose x reads it, and
# whose m answers :body. A check changes one thing about it.
#
# Run: GEM_PATH=<scratch gems>:<ruby's gems> ruby writers.rb   (Ruby 3.4)
$VERBOSE = nil
$stdout.sync = true
Warning[:experimental] = false

gem "json", "2.9.1" # json 3.x drops create_additions (row A.63)
require "date"
require "delegate"
require "erb"
require "fiddle"
require "fiddle/import"
require "forwardable"
require "json"
require "monitor"
require "openssl"
require "ostruct"
require "pathname"
require "pstore"
require "set"
require "singleton"
require "tempfile"
require "tmpdir"
require "yaml"

# Every file a check writes goes under one folder, removed at the end.
ENV["TMPDIR"] = Dir.mktmpdir("writers").tap { |root| at_exit { FileUtils.rm_rf(root) } }

RESULTS = []
def check(label)
  why = nil
  ok = begin
    yield == true
  rescue Exception => e # rubocop:disable Lint/RescueException
    why = " (#{e.class}: #{e.message.lines.first&.strip})"
    false
  end
  RESULTS << ok
  puts "#{label}: #{ok ? "ok" : "NOT OK#{why}"}"
end

module Tmp; end
SERIAL = [0]
# The same class under a constant, for what needs a name.
def named(klass) = klass.tap { Tmp.const_set(:"K#{SERIAL[0] += 1}", klass) }

def fresh(above = Object)
  Class.new(above) do
    def initialize(*) = (super(); @x = 1)
    def x = @x
    def m = :body
  end
end
def mod(&body) = Module.new(&body)
def m2 = Module.new { def m = :other }
def file(text)
  path = File.join(Dir.mktmpdir("writers"), "f.rb")
  File.write(path, text)
  path
end
def c_call(name, *args)
  types = args.map { Fiddle::TYPE_VOIDP }
  Fiddle::Function.new(Fiddle::Handle::DEFAULT[name], types, Fiddle::TYPE_VOIDP).call(*args)
end

# A. What an instance variable of an object holds

# Syntax
check("A.01") { k = fresh; k.class_eval { def w = @x = 2 }; o = k.new; o.w; o.x == 2 }
check("A.02") { k = fresh; k.class_eval { def w = (@x += 1; @x &&= @x + 1; @x = nil; @x ||= 9) }; o = k.new; o.w; o.x == 9 }
check("A.03") { k = fresh; k.class_eval { def w = (a, (@x, *b) = 1, [2, 3]) }; o = k.new; o.w; o.x == 2 }
check("A.04") { k = fresh; k.class_eval { def w = (for @x in [2] do end) }; o = k.new; o.w; o.x == 2 }
check("A.05") { k = fresh; k.class_eval { def w; raise "a"; rescue => @x; end }; o = k.new; o.w; o.x.is_a?(RuntimeError) }
check("A.06") { k = fresh; k.attr_accessor(:x); o = k.new; (o.x, b = 2, 3); o.x == 2 && (for o.x in [4] do end; o.x == 4) }
check("A.07") { k = fresh; k.attr_accessor(:x); o = k.new; begin; raise "a"; rescue => o.x; end; o.x.is_a?(RuntimeError) }
check("A.08") { k = fresh; k.attr_accessor(:x); o = k.new; o.x += 1; o&.x += 1; o.x == 3 }

# Writers made by a macro
check("A.09") { k = fresh; k.attr_writer(:x); o = k.new; o.x = 2; o.x == 2 }
check("A.10") { k = fresh; k.attr_accessor(:x); o = k.new; o.x = 2; o.x == 2 }
check("A.11") { k = fresh; k.attr(:x, true); o = k.new; o.x = 2; o.x == 2 }
check("A.12") { a = mod { attr_writer :x }; k = fresh; k.include(a); o = k.new; o.x = 2; o.x == 2 }

# A writer reached by a name or a callable
check("A.13") { k = fresh; k.attr_writer(:x); o = k.new; o.public_send("x=", 2); o.x == 2 }
check("A.14") { k = fresh; k.attr_writer(:x); o = k.new; [2].each(&o.method(:x=)); o.x == 2 }
check("A.15") { k = fresh; k.attr_writer(:x); o = k.new; w = o.method(:x=); (case 2 when w then 0 end); o.x == 2 }
check("A.16") { k = fresh; k.attr_writer(:x); o = k.new; [o, 2].inject(:x=); o.x == 2 }
check("A.17") { k = fresh; k.attr_writer(:x); o = k.new; :x=.to_proc.call(o, 2); o.x == 2 }
check("A.18") { o = fresh.new; o.to_enum(:instance_variable_set, :@x, 2).to_a; o.x == 2 }

# By the variable's name
check("A.19") { o = fresh.new; o.instance_variable_set(:@x, 2); o.x == 2 }
check("A.20") { o = fresh.new; Kernel.instance_method(:instance_variable_set).bind_call(o, :@x, 2); o.x == 2 }
check("A.21") { k = fresh; k.alias_method(:put, :instance_variable_set); o = k.new; o.put(:@x, 2); o.x == 2 }
check("A.22") { o = fresh.new; o.remove_instance_variable(:@x); o.x.nil? }

# A body or a string run with the object as self
check("A.23") { o = fresh.new; o.instance_eval { @x = 2 }; o.x == 2 }
check("A.24") { o = fresh.new; o.instance_eval("@x = 2"); o.x == 2 }
check("A.25") { o = fresh.new; o.instance_exec(2) { |v| @x = v }; o.x == 2 }
check("A.26") { k = fresh; k.define_method(:w) { @x = 2 }; o = k.new; o.w; o.x == 2 }
check("A.27") { o = fresh.new; o.define_singleton_method(:w) { @x = 2 }; o.w; o.x == 2 }
check("A.28") { o = fresh.new; def o.w = @x = 2; o.w; o.x == 2 }
check("A.29") { a = mod { def w = @x = 2 }; o = fresh.new; o.extend(a); o.w; o.x == 2 }
check("A.30") { a = mod { def w = @x = 2 }; o = fresh.new; a.instance_method(:w).bind(o).call; o.x == 2 }
check("A.31") { a = mod { def w = @x = 2 }; o = fresh.new; a.instance_method(:w).bind_call(o); o.x == 2 }
R1 = fresh
module Refines1; refine(R1) { def w = @x = 2 }; end
using Refines1
check("A.32") { o = R1.new; o.w; o.x == 2 }
check("A.33") { a = mod { attr_writer :x }; k = fresh; k.define_method(:y=, a.instance_method(:x=)); o = k.new; o.y = 2; o.x == 2 }
check("A.34") { k = fresh; k.class_eval { def w(s) = eval(s) }; o = k.new; o.w("@x = 2"); o.x == 2 }
check("A.35") { k = fresh; k.class_eval { def b = binding }; o = k.new; o.b.eval("@x = 2"); o.x == 2 }
check("A.36") { k = fresh; k.class_eval { def b = proc {} }; o = k.new; o.b.binding.eval("@x = 2"); o.x == 2 }
check("A.37") { o = fresh.new; TracePoint.new(:call) { |t| t.binding&.eval("@x = 2") }.enable { o.x }; o.x == 2 }
check("A.38") { o = fresh.new; on = true; set_trace_func(proc { |e, _, _, id, b, _| (on = false; b.eval("@x = 2")) if on && e == "call" && id == :x }); o.x; set_trace_func(nil); o.x == 2 }
check("A.39") { k = fresh; k.class_eval { def b = binding }; o = k.new; ERB.new("<% @x = 2 %>").result(o.b); o.x == 2 }
check("A.40") { k = fresh; ERB.new("<% @x = 2 %>").def_method(k, "w"); o = k.new; o.w; o.x == 2 }
check("A.41") { TOPLEVEL_BINDING.eval("@x = 1"); RubyVM::InstructionSequence.compile("@x = 2").eval; TOPLEVEL_BINDING.eval("@x") == 2 }
check("A.42") { TOPLEVEL_BINDING.eval("@x = 1"); load(file("@x = 2")); TOPLEVEL_BINDING.eval("@x") == 2 }
check("A.43") { TOPLEVEL_BINDING.eval("@x = 1"); $seen = nil; load(file("$seen = @x; @x = 2"), true); $seen == 1 && TOPLEVEL_BINDING.eval("@x") == 1 }
check("A.44") { o = fresh.new; c_call("rb_ivar_set", Fiddle.dlwrap(o), c_call("rb_intern", Fiddle::Pointer["@x"]).to_i, Fiddle.dlwrap(2)); o.x == 2 }

# Copies: a second object whose @x no initialize wrote
check("A.45") { o = fresh.new; o.instance_variable_set(:@x, 5); o.dup.x == 5 && o.clone.x == 5 }
check("A.46") { k = fresh; k.class_eval { def initialize_copy(_) = @x = nil }; k.new.dup.x.nil? && k.new.clone.x.nil? }
check("A.47") { k = fresh; k.class_eval { def initialize_dup(_) = @x = nil }; k.new.dup.x.nil? }
check("A.48") { k = fresh; k.class_eval { def initialize_clone(_) = @x = nil }; k.new.clone.x.nil? }
check("A.49") { e = fresh(StandardError).new; e.instance_variable_set(:@x, 5); f = e.exception("other"); !f.equal?(e) && f.x == 5 }
check("A.50") { e = fresh(StandardError).new; e.instance_variable_set(:@x, 5); f = (raise e, "other" rescue $!); !f.equal?(e) && f.x == 5 }
check("A.51") { e = (raise fresh(StandardError).new rescue $!).freeze; f = (raise e rescue $!); !f.equal?(e) && f.x == 1 && !f.frozen? }
check("A.52") { h = fresh(Hash).new; h.instance_variable_set(:@x, 5); h.merge({}).x == 5 && h.compact.x == 5 }
check("A.53") { s = fresh(Set).new; s.instance_variable_set(:@x, 5); (s | [1]).x == 5 && (s - [1]).x == 5 }
check("A.54") { k = Class.new(Enumerator) { attr_accessor :x }; e = k.new { |*a| a }; e.x = 5; f = e.each(1); !f.equal?(e) && f.x == 5 }
check("A.55") { k = fresh; k.instance_variable_set(:@y, 5); k.clone.instance_variable_get(:@y) == 5 && k.dup.instance_variable_get(:@y) == 5 }
check("A.56") { a = Module.new; b = Module.new; a.instance_variable_set(:@x, 1); b.instance_variable_set(:@x, 2); a.send(:initialize_copy, b); a.instance_variable_get(:@x) == 2 }
check("A.57") { o = fresh.new; o.instance_variable_set(:@x, +"a"); Ractor.make_shareable(o, copy: true).x.frozen? && !o.x.frozen? }
check("A.58") { k = named(fresh); o = k.new; o.instance_variable_set(:@x, +"a"); r = Ractor.new(o) { |c| c }; c = r.take; !c.equal?(o) && !c.x.equal?(o.x) }
check("A.59") { k = named(fresh); o = k.new; o.instance_variable_set(:@x, +"a"); r = Ractor.new { receive }; r.send(o, move: true); c = r.take; c.x == "a" && Ractor::MovedObject === o }

# Objects revived from data
check("A.60") { k = named(fresh); d = Marshal.dump(k.new).sub("i\x06".b, "i\x07".b); Marshal.load(d).x == 2 }
check("A.61") { k = named(fresh); Marshal.load("\x04\bo:#{(k.name.size + 5).chr}#{k.name}\x00".b).x.nil? }
check("A.62") { k = named(fresh); k.class_eval { def marshal_dump = [2]; def marshal_load(d) = @y = d }; Marshal.load(Marshal.dump(k.new)).x.nil? }
check("A.63") { k = named(fresh); k.class_eval { def self.json_create(_) = allocate }; JSON.parse(%({"json_class":"#{k.name}"}), create_additions: true).x.nil? }
check("A.64") { k = named(fresh); k.class_eval { def _dump(_) = "2"; def self._load(s) = allocate.tap { _1.instance_variable_set(:@x, s) } }; Marshal.load(Marshal.dump(k.new)).x == "2" }
check("A.65") { k = named(fresh); Marshal.load(Marshal.dump(k.new), ->(v) { v == 1 ? 2 : v }).x == 2 }
check("A.66") { k = named(fresh); YAML.unsafe_load("--- !ruby/object:#{k.name}\nx: 2\n").x == 2 }
check("A.67") { k = named(fresh); YAML.load("--- !ruby/object:#{k.name} {}\n", permitted_classes: [k]).x.nil? }
check("A.68") { k = named(fresh); k.class_eval { def init_with(c) = @x = c["x"].to_s }; YAML.unsafe_load("--- !ruby/object:#{k.name}\nx: 2\n").x == "2" }
check("A.69") { k = named(fresh); s = PStore.new(File.join(Dir.mktmpdir, "s")); o = k.new; o.instance_variable_set(:@x, 5); s.transaction { s[:o] = o }; s.transaction(true) { s[:o].x == 5 && !s[:o].equal?(o) } }

# Objects built with no initialize, or with another one
check("A.70") { fresh.allocate.x.nil? }
check("A.71") { k = fresh; def k.new(*) = allocate; k.new.x.nil? }
check("A.72") { k = fresh; def k.new(*) = super.tap { _1.instance_variable_set(:@x, 2) }; k.new.x == 2 && Class.instance_method(:new).bind_call(k).x == 1 }
check("A.73") { Class.new(fresh) { def initialize = nil }.new.x.nil? }
check("A.74") { k = fresh; k.prepend(mod { def initialize = nil }); k.new.x.nil? }
check("A.75") { k = fresh; k.define_method(:initialize) { nil }; k.new.x.nil? }
check("A.76") { k = fresh; k.remove_method(:initialize); k.new.x.nil? }
check("A.77") { k = fresh; k.alias_method(:initialize, :itself); k.new.x.nil? }
check("A.78") { k = fresh; o = k.new; o.instance_variable_set(:@x, 5); o.send(:initialize); o.x == 1 }
check("A.79") { k = Class.new { def initialize(f) = (return if f; @x = 1); def x = @x }; k.new(true).x.nil? }
check("A.80") { got = nil; k = Class.new { define_method(:initialize) { got = self; raise "a"; @x = 1 }; def x = @x }; (k.new rescue 0); got.x.nil? }
check("A.81") { got = []; a = Class.new { def initialize = hook }; k = Class.new(a) { define_method(:hook) { got << @x }; def initialize = (super; @x = 1) }; k.new; got == [nil] }
check("A.82") { got = []; k = Class.new { def initialize = (yield self; @x = 1); def x = @x }; k.new { |o| got << o.x }; got == [nil] }
check("A.83") { k = Class.new { @x = 1; def self.x = @x }; k.x == 1 && Class.new(k).x.nil? }
check("A.84") { k = fresh(Time); k.at(0).x.nil? && k.now.x.nil? && k.utc(2000).x.nil? && k.local(2000).x.nil? }
check("A.85") { o = fresh(Time).new; o.x == 1 && o.getlocal("+01:00").instance_of?(o.class) && o.getlocal("+01:00").x.nil? && o.getutc.x.nil? }
check("A.86") { k = fresh(Date); [k.today, k.civil(2000), k.parse("2000-01-01"), k.jd(1), k.strptime("2000-01-01")].all? { _1.instance_of?(k) && _1.x.nil? } }
check("A.87") { o = fresh(Date).new; o.x == 1 && [o + 1, o >> 1, o.next, o.prev_month].all? { _1.instance_of?(o.class) && _1.x.nil? } }
check("A.88") { fresh(Array)[1, 2].x.nil? && fresh(Hash)[1, 2].x.nil? }
check("A.89") { s = fresh(String).new; e = s.encode("UTF-16LE"); s.x == 1 && e.instance_of?(s.class) && e.x.nil? }
check("A.90") { k = Class.new(Thread) { def initialize(&) = (@x = 1; super); def x = @x }; k.new {}.join.x == 1 && k.start {}.join.x.nil? && k.fork {}.join.x.nil? }
check("A.97") { k = Class.new(DateTime) { def initialize(*); @x = 1; super; end; def x; @x; end }; k.new(2020).x.nil? }

# Library code that writes a variable of its own name on the app's object
check("A.91") { k = Class.new(Pathname) { def initialize(p) = (@path = 1; super); def p = @path }; k.new("a").p == "a" }
check("A.92") { k = Class.new(IO) { def t = @tied_io_for_writing }; k.popen("cat", "r+") { |io| io.t.is_a?(IO) } }
check("A.93") { k = Class.new(OpenSSL::X509::Store) { def initialize = (@error = 1; super); def e = @error }; k.new.e.nil? }
check("A.94") { LoadError.class_eval { def pa = @path }; begin; require "no_such_file_x"; rescue LoadError => e; end; e.pa == "no_such_file_x" }
check("A.95") { o = Object.new; o.instance_variable_set(:@mon_data, 1); o.extend(MonitorMixin); o.instance_variable_get(:@mon_data).is_a?(Monitor) }
check("A.96") { k = Class.new(SimpleDelegator) { def d = @delegate_sd_obj }; o = k.new(1); o.__setobj__(2); o.d == 2 }

# B. Which body answers a call

# def, and code that holds one
check("B.01") { k = fresh; o = k.new; Tmp.const_set(:B01, k); Tmp.module_eval("class B01; def m = :other; end"); o.m == :other }
check("B.02") { k = fresh; k.class_eval { def w = (def m = :other) }; o = k.new; o.w; k.new.m == :other }
check("B.03") { o = fresh.new; def o.m = :other; o.m == :other }
check("B.04") { o = fresh.new; class << o; def m = :other; end; o.m == :other }
check("B.05") { Class.new(fresh) { def m = :other }.new.m == :other }
check("B.06") { TOPLEVEL_BINDING.eval("def z06 = :other"); fresh.new.send(:z06) == :other }
check("B.07") { o = fresh.new; o.instance_eval { def m = :other }; o.m == :other }
check("B.08") { o = fresh.new; o.instance_exec { def m = :other }; o.m == :other }
check("B.09") { k = fresh; k.class_eval { def m = :other }; k.new.m == :other }
check("B.10") { k = fresh; k.class_exec { def m = :other }; k.new.m == :other }
check("B.11") { k = fresh; k.module_eval("def m = :other"); k.new.m == :other }
check("B.12") { k = fresh; k.class_eval { eval("def m = :other") }; k.new.m == :other }
check("B.13") { k = fresh; b = k.class_eval { binding }; b.eval("def m = :other"); k.new.m == :other }
check("B.14") { k = fresh; ERB.new("other").def_method(k, "m"); k.new.m == "other" }
check("B.15") { a = fresh; k = ERB.new("other").def_class(a, "m"); k.new.m == "other" }
check("B.16") { k = named(fresh); load(file("class #{k.name}; def m = :other; end")); k.new.m == :other }
check("B.17") { k = named(fresh); require(file("class #{k.name}; def m = :other; end")); k.new.m == :other }
check("B.18") { k = named(fresh); Tmp.autoload(:Late, file("class #{k.name}; def m = :other; end; Tmp::Late = 1")); was = k.new.m; Tmp::Late; was == :body && k.new.m == :other }
check("B.19") { k = named(fresh); RubyVM::InstructionSequence.compile("class #{k.name}; def m = :other; end").eval; k.new.m == :other }
check("B.20") { k = named(fresh); s = RubyVM::InstructionSequence.compile("class #{k.name}; def m = :other; end").to_binary; RubyVM::InstructionSequence.load_from_binary(s).eval; k.new.m == :other }
check("B.21") do
  k = named(fresh); i = RubyVM::InstructionSequence; f = file("class #{k.name}; def m = :body; end")
  i.define_singleton_method(:load_iseq) { |p| p == f ? i.compile("class #{k.name}; def m = :other; end") : nil }
  load(f); i.singleton_class.remove_method(:load_iseq); k.new.m == :other
end

# Calls that define
check("B.22") { k = fresh; k.define_method(:m) { :other }; k.new.m == :other }
check("B.23") { k = fresh; k.define_method(:m, m2.instance_method(:m)); k.new.m == :other }
check("B.24") { o = fresh.new; o.define_singleton_method(:m) { :other }; o.m == :other }
check("B.25") { TOPLEVEL_BINDING.receiver.instance_exec { define_method(:z25) { :other } }; fresh.new.send(:z25) == :other }
check("B.26") { o = fresh.new; o.singleton_class.define_method(:m) { :other }; o.m == :other }
check("B.27") { k = fresh; k.class_eval { def n = :other; alias m n }; k.new.m == :other }
check("B.28") { k = fresh; k.class_eval { def n = :other }; k.alias_method(:m, :n); k.new.m == :other }
check("B.29") { k = Class.new(fresh) { undef m; def method_missing(*) = :other }; k.new.m == :other }
check("B.30") { k = Class.new(fresh) { def method_missing(*) = :other }; k.undef_method(:m); k.new.m == :other }
check("B.31") { k = Class.new(fresh) { def m = :other }; k.remove_method(:m); k.new.m == :body }
check("B.32") { k = fresh; k.attr_reader(:m); k.new.m.nil? }
check("B.33") { k = fresh; k.class_eval { def m=(_); raise; end }; k.attr_writer(:m); o = k.new; o.m = 2; o.instance_variable_get(:@m) == 2 }
check("B.34") { k = fresh; k.attr_accessor(:m); o = k.new; o.m = 2; o.m == 2 }
check("B.35") { k = fresh; k.attr(:m); k.new.m.nil? }

# Visibility
check("B.36") { k = fresh; k.class_eval { def method_missing(*) = :other; private :m }; k.new.m == :other }
check("B.37") { k = fresh; k.class_eval { def method_missing(*) = :other; protected :m }; k.new.m == :other }
check("B.38") { k = fresh; k.class_eval { def method_missing(*) = :other; private :m }; o = k.new; was = o.m; k.send(:public, :m); was == :other && o.m == :body }
check("B.39") { a = fresh; k = Class.new(a) { def method_missing(*) = :other; private :m }; k.new.m == :other && a.new.m == :body }
check("B.40") { k = fresh; k.class_eval { def method_missing(*) = :other; private; def m = :body }; k.new.m == :other }
check("B.41") { k = fresh; def k.s = :body; def k.method_missing(*) = :other; k.private_class_method(:s); was = k.s; k.public_class_method(:s); was == :other && k.s == :body }
check("B.42") { a = Module.new { def m = :old; module_function :m; def m = :other }; Object.new.extend(a).m == :other && a.m == :old }
check("B.43") { Object.class_eval { def z43 = :body }; k = Class.new { def method_missing(*) = :other }; was = k.new.z43; TOPLEVEL_BINDING.eval("private :z43"); was == :body && k.new.z43 == :other }

# Mixing in
check("B.44") { k = Class.new(fresh); k.include(m2); k.new.m == :other }
check("B.45") { a = Module.new; k = Class.new(fresh) { include a }; o = k.new; a.include(m2); o.m == :other }
check("B.46") { TOPLEVEL_BINDING.receiver.send(:include, mod { def z46 = :other }); fresh.new.z46 == :other }
check("B.47") { k = fresh; o = k.new; k.prepend(m2); o.m == :other }
check("B.48") { a = Module.new { def m = :body }; k = Class.new { include a }; o = k.new; a.prepend(m2); o.m == :other }
check("B.49") { o = fresh.new; o.extend(m2); o.m == :other }
check("B.50") { k = Class.new(fresh); m2.send(:append_features, k); k.new.m == :other }
check("B.51") { k = fresh; m2.send(:prepend_features, k); k.new.m == :other }
check("B.52") { o = fresh.new; m2.send(:extend_object, o); o.m == :other }
check("B.53") { a = m2; def a.append_features(_) = nil; k = Class.new(fresh); k.include(a); k.new.m == :body && a.instance_method(:m).owner == a }
check("B.54") { o = fresh.new; o.singleton_class.include(mod { def z54 = :other }); o.singleton_class.prepend(m2); o.m == :other && o.z54 == :other }

# Hooks the interpreter runs by itself
check("B.55") { k = fresh; def k.method_added(n) = (n == :m && !@done && (@done = true) && define_method(:m) { :other }); k.class_eval { def m = :body }; k.new.m == :other }
check("B.56") { o = fresh.new; def o.singleton_method_added(n) = (n == :m && singleton_class.remove_method(:m)); def o.m = :other; o.m == :body }
check("B.57") { k = Class.new(fresh) { def m = :other; def self.method_removed(_) = define_method(:m) { :third } }; k.remove_method(:m); k.new.m == :third }
check("B.58") { a = fresh; def a.inherited(k) = (super; k.define_method(:m) { :other }); Class.new(a).new.m == :other }
check("B.59") { a = Module.new; def a.included(k) = k.define_method(:m) { :other }; k = fresh; k.include(a); k.new.m == :other }
check("B.60") { s = Module.new; def s.const_added(n) = const_get(n).define_method(:m) { :other }; s.const_set(:A, fresh); s::A.new.m == :other }

# Refinements
R2 = fresh
module Refines2; refine(R2) { def m = :other }; end
using Refines2
check("B.61") { R2.new.m == :other }
check("B.62") { R2.new.send(:m) == :other && [R2.new].map(&:m) == [:other] && R2.new.method(:m).call == :other }
R3 = fresh
module Refines3; refine(R3) { def m = :other }; end
module Uses3; using Refines3; def self.go = R3.new.m; end
check("B.63") { Uses3.go == :other && R3.new.m == :body }
R4 = fresh
module Body4; def m = :other; end
module Refines4; refine(R4) { import_methods Body4 }; end
using Refines4
check("B.64") { R4.new.m == :other }

# Accessors of a value class
check("B.65") { k = Struct.new(:m, :hash); k.new(1, 2).m == 1 && k.new(1, 2).hash == 2 }
check("B.66") { Data.define(:m, :class).new(m: 1, class: 2).class == 2 }

# No entry found
check("B.67") { k = fresh; k.class_eval { def method_missing(n, *) = [:other, n] }; k.new.zz == [:other, :zz] }
check("B.68") { k = fresh; k.class_eval { def method_missing(*) = :other; def respond_to_missing?(*) = true }; k.new.method(:zz).call == :other }
check("B.69") { k = fresh; k.class_eval { def to_ary = [1]; def respond_to?(n, all = false) = n != :to_ary && super }; o = k.new; [o].flatten == [o] && fresh.new.then { |p| def p.to_ary = [1]; [p].flatten == [1] } }

# A body run on a receiver with no table changed
check("B.70") { a = fresh; k = Class.new(a) { def m = :other }; a.instance_method(:m).bind(k.new).call == :body }
check("B.71") { a = fresh; k = Class.new(a) { def m = :other }; a.instance_method(:m).bind_call(k.new) == :body }
check("B.72") { k = fresh; f = k.new.method(:m).unbind; o = k.new; def o.m = :other; f.bind(o).call == :body }
check("B.73") { k = Class.new(fresh) { def m = :other }; k.new.method(:m).super_method.call == :body }
check("B.74") { k = fresh; o = k.new; f = o.method(:m); k.define_method(:m) { :other }; o.m == :other && f.call == :body }
check("B.75") { o = fresh.new; b = proc { [:other, @x] }; o.instance_exec(&b) == [:other, 1] }

# Copies of an object or a class, and a class by its name
check("B.76") { o = fresh.new; def o.m = :other; o.clone.m == :other && o.dup.m == :body }
check("B.77") { k = fresh; c = k.clone; k.define_method(:m) { :other }; k.new.m == :other && c.new.m == :body }
check("B.78") { a = Module.new; a.send(:initialize_copy, m2); fresh.new.extend(a).m == :other }
check("B.79") { a = Module.new { def m = :body }; k = Class.new { include a }; o = k.new; a.send(:initialize) { def m = :other }; o.m == :other }
check("B.80") { Class.new(fresh) { def m = :other }.new.m == :other && Class.allocate.tap { |c| c.send(:initialize, fresh) { def m = :other } }.new.m == :other }
check("B.81") { k = named(fresh); a = m2; Tmp.const_set(:Mixed, a); d = Marshal.load("\x04\be:\x0FTmp::Mixedo:#{(k.name.size + 5).chr}#{k.name}\x00".b); d.m == :other && d.is_a?(k) }
check("B.82") { Tmp.const_set(:Named, fresh); Tmp.send(:remove_const, :Named); Tmp.const_set(:Named, Class.new { def m = :other }); Tmp::Named.new.m == :other }
check("B.83") { Tmp.const_set(:Set1, fresh); Tmp.module_eval("Set1 = Class.new { def m = :other }"); Tmp::Set1.new.m == :other }
check("B.84") { o = named(fresh).new; r = Ractor.new { receive; 1 }; r.send(o, move: true); r.take; (o.m rescue $!).is_a?(Ractor::MovedError) }
check("B.85") { a = [].method(:each).owner.instance_method(:each).source_location; RubyVM::YJIT.enable; a.nil? && !Array.instance_method(:each).source_location.nil? }
check("B.86") { k = fresh; k.class_eval { def n = :other }; c_call("rb_define_alias", Fiddle.dlwrap(k), Fiddle::Pointer["m"], Fiddle::Pointer["n"]); k.new.m == :other }

# The definers above, reached by a name, a callable, or another name
check("B.87") { k = fresh; k.send(:define_method, :m) { :other }; k.new.m == :other }
check("B.88") { k = fresh; Module.instance_method(:define_method).bind_call(k, :m) { :other }; k.new.m == :other }
check("B.89") { k = Class.new(fresh) { def method_missing(*) = :other }; [:m].each(&k.method(:undef_method)); k.new.m == :other }
check("B.90") { k = fresh; k.singleton_class.alias_method(:make, :define_method); k.make(:m) { :other }; k.new.m == :other }

# The standard library's definers
check("B.91") { k = fresh; k.class_eval { extend Forwardable; def_delegator :@x, :to_s, :m }; k.new.m == "1" }
check("B.92") { k = fresh; k.class_eval { extend Forwardable; delegate m: :itself; def itself = Struct.new(:m).new(:other) }; k.new.m == :other }
check("B.93") { o = fresh.new; o.extend(SingleForwardable); o.def_delegator("'other'", :to_s, :m); o.m == "other" }
check("B.94") { k = fresh; def (t = k.new).m = :other; DelegateClass(k).new(t).m == :other && SimpleDelegator.new(t).m == :other }
check("B.95") { o = OpenStruct.new; o.zz.nil? && (o.zz = 1; o.singleton_methods.include?(:zz)) && OpenStruct.new(class: 2).class == 2 }
check("B.96") { k = fresh; k.include(Singleton); (k.new rescue $!).is_a?(NoMethodError) && k.instance.equal?(k.instance) }
check("B.97") { a = Module.new { extend Fiddle::Importer; dlload Fiddle::Handle::DEFAULT; def self.abs(_) = :body; extern "int abs(int)" }; a.abs(-3) == 3 }

# C. The same C functions behind a gem's name
if ENV["WRITERS_NO_GEMS"].nil?
  require "active_support/all"
  require "active_support/testing/time_helpers"
  require "active_model"
  require "active_record"
  require "zeitwerk"
  require "minitest/mock"

  # A record class with no database: its schema is given, not read.
  class Row < ActiveRecord::Base
    self.table_name = "rows"
    self.primary_key = "id"
    def self.load_schema! = @columns_hash = {}
    def self.with_connection = yield(nil)
    def self.table_exists? = true
    after_initialize { @hooked = 1 }
    def initialize(*) = (super; @x = 1)
    def x = @x
  end

  check("C.01") { k = fresh; k.class_attribute(:m); k.m = 2; o = k.new; was = o.m; o.m = 3; was == 2 && o.m == 3 }
  check("C.02") { k = named(fresh); k.mattr_accessor(:m); k.m = 2; k.new.m == 2 }
  check("C.03") { k = named(fresh); k.thread_mattr_accessor(:m); k.m = 2; k.new.m == 2 }
  check("C.04") { k = fresh; k.delegate(:m, to: :other); k.class_eval { def other = Struct.new(:m).new(:other) }; k.new.m == :other }
  check("C.05") { k = fresh; k.delegate_missing_to(:x); k.new.succ == 2 }
  check("C.06") { k = fresh; k.alias_attribute(:m, :x); k.new.m == 1 }
  check("C.07") { k = Class.new { attr_internal_accessor :x }; o = k.new; o.x = 2; o.instance_variable_get(:@_x) == 2 }
  check("C.08") { k = fresh; k.redefine_method(:m) { :other }; o = k.new; was = o.m; o.singleton_class.redefine_method(:m) { :third }; was == :other && o.m == :third }
  check("C.09") { k = Class.new(fresh) { def method_missing(*) = :other }; k.remove_possible_method(:m); k.new.m == :other }
  check("C.10") { a = Module.new { extend ActiveSupport::Concern; included { def m = :other } }; k = fresh; k.include(a); k.new.m == :other }
  check("C.11") { k = named(Class.new(fresh)); k.concerning(:Extra) { def m = :other }; k.new.m == :other }
  check("C.12") { k = fresh; k.include(ActiveSupport::Configurable); k.send(:config_accessor, :m) { 2 }; k.new.m == 2 }
  check("C.13") { k = fresh; k.attr_accessor(:x); o = k.new; seen = nil; o.with(x: 2) { seen = o.x }; seen == 2 && o.x == 1 }
  check("C.14") { k = fresh; b = k.instance_method(:m); ActiveSupport::Deprecation.new("9", "a").tap { _1.silenced = true }.deprecate_methods(k, :m); k.instance_method(:m) != b && k.new.m == :body }
  check("C.15") { k = fresh; k.include(ActiveSupport::Callbacks); k.define_callbacks(:go); k.set_callback(:go, :before) { @x = 2 }; o = k.new; o.run_callbacks(:go); o.x == 2 }
  check("C.16") { k = fresh; ActiveSupport.on_load(:writers) { def m = :other }; ActiveSupport.run_load_hooks(:writers, k); k.new.m == :other }
  check("C.17") { k = fresh; k.include(ActiveSupport::Rescuable); k.rescue_from(StandardError) { @x = 2 }; o = k.new; o.rescue_with_handler(StandardError.new); o.x == 2 }
  check("C.18") { Object.new.extend(ActiveSupport::Testing::TimeHelpers).instance_exec { def after_teardown = nil; travel_to(Time.at(0)); y = Time.now.to_i; travel_back; y == 0 } }
  check("C.19") { k = fresh; k.attr_accessor(:x); k.include(ActiveModel::AttributeAssignment); o = k.new; o.assign_attributes("x" => 2); o.x == 2 }
  check("C.20") { k = named(fresh); k.attr_accessor(:x); k.new.try(:x=, 2) == 2 }
  check("C.21") { k = named(Class.new { include ActiveModel::Attributes; attribute :m, :integer }); o = k.new; o.m = "2"; o.m == 2 }
  check("C.22") { o = fresh.new; o.instance_variable_set(:@x, 5); o.deep_dup.x == 5 }
  check("C.23") { r = Row.instantiate({ "id" => 1 }); r.is_a?(Row) && r.x.nil? && r.instance_variable_get(:@hooked) == 1 }
  check("C.24") { r = Row.allocate.init_with_attributes(Row.attributes_builder.build_from_database({}, {})); r.x.nil? }
  check("C.25") { r = Row.new; r.instance_variable_set(:@x, 5); n = r.becomes(Class.new(Row)); n.x == 1 && n.instance_variable_get(:@attributes).equal?(r.instance_variable_get(:@attributes)) }
  check("C.26") { o = fresh.new; o.stub(:m, :other) { o.m == :other } && o.m == :body }
  check("C.27") do
    d = Dir.mktmpdir; File.write("#{d}/late_named.rb", "class LateNamed; def m = :body; end")
    l = Zeitwerk::Loader.new; l.push_dir(d); l.enable_reloading; l.setup
    a = LateNamed; File.write("#{d}/late_named.rb", "class LateNamed; def m = :other; end"); l.reload
    !LateNamed.equal?(a) && LateNamed.new.m == :other && a.new.m == :body
  end
end

puts "#{RESULTS.count(true)} ok, #{RESULTS.count(false)} not ok (ruby #{RUBY_VERSION})"
exit(RESULTS.all? ? 0 : 1)
