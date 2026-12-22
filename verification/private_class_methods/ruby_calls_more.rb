# Does Ruby's own C code run a private method of these names, with an
# argument, on an object it is handed? Each row defines the method private,
# hands the object to a core or standard library call, and says what arrived.
require "time"
got = nil
rows = {}
try = ->(label, &body) { got = :not_run; begin; body.call; rescue Exception => e; rows[label] = "#{got.inspect} (#{e.class})"; next; end; rows[label] = got.inspect }
klass = ->(name, base = Object, &body) { Class.new(base) { define_method(name) { |*a, **k| got = [a.map(&:class), k.keys]; body&.call(*a) }; private name } }

try.("dig          [o].dig(0, :a)") { [klass.(:dig).new].dig(0, :a) }
try.("dig          {a: o}.dig(:a, :b)") { { a: klass.(:dig).new }.dig(:a, :b) }
try.("rand         [1, 2].shuffle(random: o)") { [1, 2, 3].shuffle(random: klass.(:rand) { 0 }.new) }
try.("rand         [1, 2].sample(random: o)") { [1, 2, 3].sample(random: klass.(:rand) { 0 }.new) }
try.("utc_to_local Time.now.localtime(o)") { Time.now.localtime(klass.(:utc_to_local) { |t| t }.new) }
try.("local_to_utc Time.new(2000, in: o)") { Time.new(2000, 1, 1, 0, 0, 0, in: klass.(:local_to_utc) { |t| t }.new) }
try.("divmod       Time.at(o)") { Time.at(klass.(:divmod, Numeric) { [0, 0] }.new) }
try.("getbyte      Marshal.load(o)") { Marshal.load(klass.(:getbyte) { 4 }.new) }
try.("[]           encode(fallback: o)") { "\u00e9".encode("US-ASCII", fallback: klass.(:[]) { "e" }.new) }
try.("kernel_sleep Fiber scheduler") do
  s = Class.new { define_method(:kernel_sleep) { |*a| got = [a.map(&:class), []] }; define_method(:block) { |*| }; define_method(:unblock) { |*| }; define_method(:io_wait) { |*| }; define_method(:close) { }; define_method(:fiber) { |&b| Fiber.new(blocking: false, &b).tap(&:resume) }; private :kernel_sleep }.new
  Thread.new { Fiber.set_scheduler(s); Fiber.schedule { sleep 0 } }.join
end
try.("detailed_message  e.full_message") { Class.new(StandardError) { define_method(:detailed_message) { |*a, **k| got = [a.map(&:class), k.keys]; "m" }; private :detailed_message }.new.full_message }
try.("seek         IO.copy_stream(o, w, 1, 1)") { o = Class.new { define_method(:seek) { |*a| got = [a.map(&:class), []]; 0 }; def read(*) = nil; def readpartial(*) = raise(EOFError); private :seek }.new; IO.copy_stream(o, File::NULL, 1, 1) }
try.("match        Regexp-like in grep") { ["a"].grep(klass.(:match).new) }
try.("===          private, in case") { c = klass.(:===).new; case 1 when c then 1 end }
try.("min/max      Range#minmax") { (klass.(:<=>) { 0 }.new..klass.(:<=>) { 0 }.new).min }
try.("strftime     Time#strftime? none") { got = :none }
try.("write        $stderr = o; warn") { old = $stderr; $stderr = klass.(:write) { 1 }.new; warn "x"; $stderr = old }
try.("quo          Time#-(o)? ") { Time.now - klass.(:quo, Numeric) { 0r }.new }
try.("puts         Kernel#puts with $stdout = o") { old = $stdout; o = Class.new { define_method(:puts) { |*a| got = [a.map(&:class), []] }; def write(*) = 1; private :puts }.new; $stdout = o; Kernel.puts "x"; $stdout = old }
try.("warn         Warning.warn replaced, private") { w = Warning.singleton_class; w.send(:define_method, :warn) { |*a, **k| got = [a.map(&:class), k.keys] }; w.send(:private, :warn); Kernel.warn "x" }
puts RUBY_DESCRIPTION
rows.each { |k, v| puts "#{k.ljust(46)} #{v}" }
