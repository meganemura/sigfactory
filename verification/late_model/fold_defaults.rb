# frozen_string_literal: true

# Run ruby PATH and bundle exec bin/probe -j 2 PATH. Each script has
# its own Pic and is executed separately, including untyped cases.
CASES = {
  bound_reduce: '[Pic, :size].method(:reduce).call(["m", "k"].join)',
  bound_inject: '[Pic, :size].public_method(:inject)[["m", "k"].join]',
  unbound: 'Enumerable.instance_method(:reduce).bind_call([Pic, :size], ["m", "k"].join)',
  direct: '[Pic, :size].reduce(["m", "k"].join)',
  send: 'Pic.send(["m", "k"].join, :size)',
  control: 'nil'
}.map do |key, call|
  source = <<~'RB' + call + "\n"
    class Pic
      def size = 1
      def self.setting = true
      def self.mk(name, flag: setting)
        class_eval("def #{name} = 'x'")
      end
      mk(:other)
    end
  RB
  [key.to_s, source, "Pic.new.size", "Pic#size"]
end

if $PROGRAM_NAME == __FILE__
  CASES.each do |name, source, expression, _|
    pid = fork do
      eval(source)
      value = eval(expression)
      abort name unless value == (name == "control" ? 1 : "x")
      p [name, value]
    end
    abort name unless Process.wait2(pid).last.success?
  end
end
