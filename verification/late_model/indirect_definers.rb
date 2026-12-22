# frozen_string_literal: true

# Run with ruby PATH to observe every value even when the checker declines.
# Run with bundle exec bin/probe -j 2 PATH for the generated signatures.
# DIRECT_ONLY=1 isolates the baseline method replacement cases.
direct = {
  direct: 'define_method(:title) { 1 }',
  plain: 'send(:define_method, :title) { 1 }',
  nested: 'public_send(:send, :define_method, :title) { 1 }',
  boxed: 'method(:send).call(:define_method, :title) { 1 }',
  capture: 'method(:define_method).call(:title) { 1 }',
  bracket: 'method(:define_method)[:title] { 1 }',
  double: 'send(:send, :define_method, :title) { 1 }',
  local: 'make = method(:define_method); make.call(:title) { 1 }',
  composed_name: 'send(:define_method, :ti.to_s + "tle") { 1 }',
  untouched: 'nil'
}.map do |name, operation|
  src = <<~RB
    class Badge
      def title = "ok"
      def label = title
    end
    class Child < Badge
      #{operation}
    end
  RB
  [name.to_s, src, "Child.new.label", "::Badge#label"]
end

helpers = {
  direct: 'replace({title: 1})',
  captured: 'fn = method(:replace); fn.call({title: 1})',
  indirect: '[:replace].each { |n| send(n, {title: 1}) }',
  mapped: '[{title: 1}].map(&method(:replace))',
  public_call: 'public_method(:replace)[{title: 1}]',
  bound: 'Helper.instance_method(:replace).bind_call(self, {title: 1})',
  instance_exec: 'instance_exec({title: 1}, &method(:replace))',
  control: 'nil'
}.map do |name, expr|
  src = <<~RB
    module M
      def self.title = "ok"
      def self.second = "also"
    end
    class Reader
      def label = M.title
    end
    class Helper
      def replace(names)
        saved = names.to_h { |key, _| [key, M.method(key)] }
        names.each { |key, value| M.define_singleton_method(key) { value } }
        saved
      end
      def setup
        replace({second: 1})
      end
    end
    class Child < Helper
      def install
        #{expr}
      end
    end
  RB
  ["helper_#{name}",src,"Child.new.install; Reader.new.label","::Reader#label"]
end

CASES = ENV["DIRECT_ONLY"] == "1" ? direct : direct + helpers

if $PROGRAM_NAME == __FILE__
  CASES.each do |name, source, expression, _|
    expected = %w[untouched helper_control].include?(name) ? "ok" : 1
    pid = fork do
      eval(source)
      actual = eval(expression)
      abort "#{name}: expected #{expected.inspect}, got #{actual.inspect}" unless actual == expected
      puts "#{name}: #{actual.inspect}"
    end
    abort name unless Process.wait2(pid).last.success?
  end
end
