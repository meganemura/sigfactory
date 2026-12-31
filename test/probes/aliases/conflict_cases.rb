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
