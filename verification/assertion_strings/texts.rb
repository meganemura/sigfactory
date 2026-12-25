# frozen_string_literal: true

# Texts asked of the guard for writes of a local through a binding: the place it names, or nil.
#   cd <sigfactory> && bundle exec ruby -Itest -Ilib <this file>
require "test_helper"; load File.expand_path("test/frame_writes_test.rb")
s = FrameWritesTest.new("x"); w = "\"x = 'q'; 0\""
[ "assert_difference(#{w}, 0) { }","assert_difference(*[#{w}], 0) { }", "send(:assert_difference, #{w}, 0) { }", "send(\"assert_difference\", #{w}) { }", "__send__(:assert_changes, #{w}) { }", "method(:assert_difference).call(#{w}, 0) { }", "alias_method :zdiff, :assert_difference; zdiff(#{w}, 0) { }", "alias zdiff assert_difference",
 "%i[assert_difference].each { |n| send(n, #{w}) { } }", "n = :assert_difference; send(n, #{w}) { }", "n = \"assert_#{'#'}{k}\"; code = #{w}; send(n, code) { }", "send(n, code) { }", "send(n, *codes) { }", "send(n, CODE) { }", "public_send(\"assert_\#{k}\", code) { }", "instance_method(:assert_no_changes).bind_call(self, #{w}) { }", "class T; define_method(:zd, instance_method(:assert_difference)); end",
 "ActiveSupport::Testing::Assertions.instance_method(n).bind_call(self, #{w}) { }", "method(n).call(#{w}) { }", "method(n).to_proc.call(#{w}) { }", "method(\"assert_\#{k}\").call(code) { }",
 "def assert_difference(e, n = 1, &b) = super(\"x = 'q'; \#{e}\", n, &b)", "def assert_difference(e, n = 1, &b) = super", "def zwrap(code, &run) = assert_difference(code, 0, &run)\nzwrap(#{w}) { }", "delegate :assert_difference, to: :@test\nassert_difference(#{w}) { }", "@test.assert_difference(#{w}) { }",
 "assert_difference(\"x << 'q'; 0\", 0) { }", "assert_difference(\"@z = 'q'; 0\", 0) { }", "assert_difference(\"x.push('q').size\", 1) { }", "assert_difference(\"x.concat(['q']).size\", 1) { }", "assert_difference(\"x[0] = 'q'; 0\", 0) { }",
 "assert_difference(\"Order.count\", 0) { }", "assert_difference(\"x.size\", 0) { }", "assert_no_difference([\"a.b\", \"c.d\"]) { }", "assert_difference(-> { x = 'q'; 0 }, 0) { }", "public_send(kind, code)", "public_send(\"\#{n}_path\", code)"
].each { |t| t = t.gsub('\#', '#'); puts "%-85s %s" % [t[0, 85].inspect, s.send(:anywhere, t).inspect[0, 40]] rescue puts "#{t} #{$!.message[0,90]}" }
$stdout.flush; exit!
