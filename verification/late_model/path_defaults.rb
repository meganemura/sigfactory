# frozen_string_literal: true

# Run ruby PATH before bundle exec bin/probe -j 2 PATH. The probe may skip
# execution of untyped cases. These strings deliberately remain mutable.
CASES = {
  computed: '(name.replace("size"); Object)::String',
  frame: '(binding.local_variable_set(:name, :size); Object)::String',
  nested: '(name.replace("size"); Object)::Math::PI',
  rooted: '::Object::String',
  relative: 'Math::PI',
  bare: 'strict_loading_by_default',
  explicit: 'self.strict_loading_by_default',
  instance: '@setting'
}.map do |key, expr|
  source = <<~'RB'.sub("DEFAULT", expr)
    # frozen_string_literal: false
    class Pic
      def size = 1
      def self.strict_loading_by_default = true
      def self.mk(name, extra: DEFAULT)
        class_eval("def #{name} = 'x'")
      end
      mk('other')
    end
  RB
  [key.to_s, source, "Pic.new.size", "Pic#size"]
end

if $PROGRAM_NAME == __FILE__
  CASES.each do |name, source, expression, _|
    expected = %w[computed frame nested].include?(name) ? "x" : 1
    pid = fork do
      eval(source)
      value = eval(expression)
      abort name unless value == expected
      p [name, value]
    end
    abort name unless Process.wait2(pid).last.success?
  end
end
