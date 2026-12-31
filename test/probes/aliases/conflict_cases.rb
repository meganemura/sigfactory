# frozen_string_literal: true

# A method with multiple possible targets can still copy an evaluator
# before any of the replacements run. Its copy can later reopen Q.
CASES = []
%i[alias_method send].each do |original|
  %i[instance_eval class_eval module_eval].each do |runner|
    call = original == :send ? "c(:alias_method, :z, :#{runner})" : "c(:z, :#{runner})"
    source = <<~RUBY
      class Q
        def get = "s"
      end
      class Bridge#{runner == :instance_eval ? "" : " < Module"}
        class << self
          alias_method(:mirror, alias_method(:a, :#{original}))
          alias_method(:mirror, alias_method(:b, :#{original}))
          alias_method(:mirror, alias_method(:c, :#{original}))
          def step3; singleton_class.alias_method(:c, :b); end
          def step2; singleton_class.alias_method(:b, :a); end
          def step1; singleton_class.alias_method(:a, :attr_reader); end
        end
        #{call}
      end
      def fire(x); Bridge.new.z(x); end
    RUBY
    CASES << ["#{original}-#{runner}", source, 'fire("class ::Q; def get = 8; end"); Q.new.get']
  end
end

CASES << ["unbound-evaluator", <<~RUBY, 'fire("class ::Q; def get = 8; end"); Q.new.get']
  class Q
    def get = "s"
  end
  class Bridge
    class << self
      alias_method(:mirror, alias_method(:a, :send))
      alias_method(:mirror, alias_method(:b, :send))
      alias_method(:mirror, alias_method(:c, :send))
      def swap
        singleton_class.alias_method(:c, :b)
        singleton_class.alias_method(:b, :a)
        singleton_class.alias_method(:a, :attr_reader)
      end
    end
    HANDLE = c(:instance_method, :instance_eval)
  end
  def fire(x); Bridge::HANDLE.bind(Bridge.new).call(x); end
RUBY

sample = CASES.first.fetch(1)
expression = CASES.first.fetch(2)
CASES << ["copied-strings", sample.sub("c(:z, :instance_eval)", 'c "z", "instance_eval"'), expression]
CASES << ["copied-stable", sample.sub(":a, :attr_reader", ":a, :alias_method"), expression]
CASES << ["ordinary-copy", sample.sub("c(:z, :instance_eval)", "alias_method :z, :instance_eval"), expression]
CASES << ["typed", 'class Q; def get = "s"; end', "Q.new.get"]

compact = sample.sub(/    def step3.*?    def step1; .*?; end/m, <<~RUBY.chomp)
  def swap
    singleton_class.alias_method(:c, :b)
    singleton_class.alias_method(:b, :a)
    singleton_class.alias_method(:a, :attr_reader)
  end
RUBY
CASES << ["one-swap", compact, expression]

%i[method public_method].each do |lookup|
  %i[class_eval instance_eval module_eval].each do |runner|
    code = sample.gsub(":alias_method)", ":#{lookup})")
                 .sub("c(:z, :instance_eval)", "HANDLE = c(:#{runner})")
                 .sub("Bridge.new.z(x)", "Bridge::HANDLE.call(x)")
    CASES << ["lookup-#{lookup}-#{runner}", code, expression]
  end
  handle = compact.gsub(":alias_method)", ":#{lookup})")
                  .sub("c(:z, :instance_eval)", "HANDLE = c(:class_eval)")
                  .sub("Bridge.new.z(x)", "Bridge::HANDLE.call(x)")
  CASES << ["one-swap-#{lookup}", handle, expression]
  CASES << ["rebound-#{lookup}", handle.sub("HANDLE.call(x)", "HANDLE.unbind.bind_call(Q, x)"), expression]
end

# The two arguments can name attributes without changing how a lookup
# reaches the evaluator. Keep the original method maker in that case.
%i[method public_method instance_method public_instance_method].each do |kind|
  unbound = kind.to_s.include?("instance")
  text = <<~RUBY
    class Q
      def get = "s"
    end
    class Bridge
      class << self
        alias c attr_reader
        def swap; singleton_class.alias_method(:c, :class_eval); end
      end
      c(:#{kind}, :attr_writer)
      HANDLE = #{kind}(:#{unbound ? :instance_eval : :class_eval})
    end
    def fire(x); Bridge::HANDLE.#{unbound ? 'bind_call(Bridge.new, x)' : 'call(x)'}; end
  RUBY
  CASES << ["attributes-#{kind}", text, expression]
  CASES << ["strings-#{kind}", text.sub("c(:#{kind}, :attr_writer)", %Q[c("#{kind}", "attr_writer")]), expression]
end

reader = CASES.find { _1.first == "attributes-method" }.fetch(1)
%i[class_eval send attr_reader].each do |other|
  CASES << ["other-#{other}", reader.sub(":attr_writer", ":#{other}"), expression]
end
CASES << ["before-readers", reader.sub("  c(:method, :attr_writer)\n  HANDLE = method(:class_eval)", "  HANDLE = method(:class_eval)\n  c(:method, :attr_writer)"), expression]
CASES << ["bound-again", reader.sub("HANDLE.call(x)", "HANDLE.unbind.bind_call(Q, x)"), expression]
CASES << ["copy-cycle", reader.sub("def swap;", "def swap; singleton_class.alias_method(:c, :c);"), expression]

# A copy can also replace a runner that already exists.
%i[alias_method send].each do |original|
  [sample, compact].each_with_index do |template, index|
    source = template.gsub(":alias_method)", ":#{original})")
    prefix = original == :send ? ":alias_method, " : ""
    %i[send public_send __send__ attr_reader].each do |target|
      %i[instance_eval method].each do |origin|
        next if target == :attr_reader && origin == :instance_eval

        use = origin == :method ? "(:instance_eval).call(x)" : "(x)"
        text = source.sub("c(:z, :instance_eval)", "c(#{prefix}:#{target}, :#{origin})")
                     .sub("Bridge.new.z(x)", "Bridge.new.#{target}#{use}")
        CASES << ["replace-#{index}-#{original}-#{target}-#{origin}", text, expression]
      end
    end
  end
end

%i[alias_method send].each do |original|
  prefix = original == :send ? ":alias_method, " : ""
  code = compact.gsub(":alias_method)", ":#{original})")
                .sub("c(:z,", "c(#{prefix}:*,")
                .sub(".z(x)", ".*(x)")
  CASES << ["operator-#{original}", code, expression]
end

pattern = <<~'RUBY'
  class Q
    def get = "s"
  end
  class Bridge
    class << self
      alias c attr_reader
      def swap; singleton_class.alias_method(:c, :class_eval); end
    end
    c(:zoom, :attr_writer)
  end
  class Driver < Module
    def self.install(suffix)
      singleton_class.alias_method("z#{suffix}", :instance_eval)
    end
  end
  def fire(x); Driver.install("oom"); Driver.zoom(x); end
RUBY
CASES << ["prefix-copy", pattern, expression]
CASES << ["suffix-copy", pattern.sub('z#{suffix}', '#{suffix}m').sub('"oom"', '"zoo"'), expression]
CASES << ["pattern-accessor", pattern.sub("attr_reader", "attr_accessor"), expression]
star = CASES.find { _1.first == "operator-alias_method" }.fetch(1)
CASES << ["infix", star.sub("Bridge.new.*(x)", "Bridge.new * x"), expression]
CASES << ["operator-cycle", star.sub("def swap", "def swap; singleton_class.alias_method(:a, :c)"), expression]
CASES << ["operator-handle", star.sub(":instance_eval)", ":method)").sub(".*(x)", ".*(:instance_eval).call(x)"), expression]
CASES << ["pattern-first", pattern.sub(/class Bridge.*?^end\n/m, "").sub("def fire", pattern[/class Bridge.*?^end\n/m] + "def fire"), expression]
CASES << ["symbol-copy", pattern.sub('"z#{suffix}"', ':"z#{suffix}"'), expression]
CASES << ["infix-copy", pattern.sub('z#{suffix}', 'z#{suffix}m').sub('"oom"', '"oo"'), expression]
CASES << ["ordinary-driver", pattern.sub("Driver < Module", "Driver"), expression]

%i[alias_method send].each do |original|
  source = CASES.find { _1.first == "operator-#{original}" }.fetch(1)
  [
    '.method(:*).call(x)', '.public_method("*")[x]', '.method(:*).to_proc.call(x)',
    '.method(:*).unbind.bind_call(Bridge.new, x)', '.then { |obj| [x].map(&obj.method(:*)) }',
    '.then { |obj| Bridge.instance_method(:*).bind_call(obj, x) }',
    '.then { |obj| :*.to_proc.call(obj, x) }', '.then { |obj| obj.__send__(["*"].join, x) }'
  ].each_with_index do |use, index|
    CASES << ["operator-dispatch-#{original}-#{index}", source.sub(".*(x)") { use }, expression]
  end
end
