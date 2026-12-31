# frozen_string_literal: true

require_relative "parts"

VALUES = [nil, 1, false, "pear", :red].freeze
CASES = VALUES.product(VALUES, %i[plain nested two symbol]).freeze
KINDS = { NilClass => :nil, Integer => :int, FalseClass => :bool, String => :str, Symbol => :sym }.freeze

def program_text
  methods = CASES.each_with_index.map do |(seed, value, form), i|
    write = '#{@x' + i.to_s + ' = ' + value.inspect + '}'
    expression = case form
                 when :plain then '"first ' + write + '"'
                 when :nested then '"outer #{"inner ' + write + '"}"'
                 when :two then '"#{@x' + i.to_s + ' = 8} ' + write + '"'
                 when :symbol then ':"label ' + write + '"'
                 end
    <<~SRC
      def build#{i}
        @x#{i} = #{seed.inspect}
        @label#{i} = #{expression}
      end
      def read#{i}
        @x#{i}
      end
    SRC
  end
  "class Shop\n#{methods.join}end\n"
end

def status(types, value)
  return :unknown unless types

  types.include?(KINDS.fetch(value.class)) ? :covered : :missed
end

text = program_text
scope = Module.new
scope.module_eval(text)
checker = Sigfactory::Semantics::IvarChecker.new
[Sigfactory::Semantics::Translator, WithParts].each do |klass|
  translator = klass.new
  program = translator.translate(text)
  fields = checker.check_program_lean(program)
  reads = checker.check_results_lean(program, translator: translator)
  counts = Hash.new(0)
  CASES.each_with_index do |(_seed, value, form), i|
    shop = scope.const_get(:Shop).new
    label = shop.public_send("build#{i}")
    observed = shop.public_send("read#{i}")
    raise unless observed == value && label == shop.instance_variable_get("@label#{i}")

    field = fields.fetch(["Shop", "@x#{i}"]).types
    outer = fields.fetch(["Shop", "@label#{i}"]).types
    reader = reads.fetch(["Shop", "read#{i}"])
    counts[[form, :field, status(field, observed)]] += 1
    counts[[form, :reader, status(reader, observed)]] += 1
    counts[[form, :label, status(outer, label)]] += 1
  end
  puts klass
  p counts
end
