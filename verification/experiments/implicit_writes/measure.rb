# frozen_string_literal: true

require_relative "translate"

KINDS = { NilClass => :nil, Integer => :int, Symbol => :sym, FalseClass => :bool, String => :str }.freeze
GAMMA = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated].freeze

def fixture(cases, explicit_nil)
  source = +"class Shop\n"
  cases.each_with_index do |(form, body, value), i|
    body = "nil" if explicit_nil && body.empty?
    write = "(@x#{i} = #{value.inspect})"
    signature, expression = case form
                            when :positional then ["(value = #{write})", body]
                            when :keyword then ["(value: #{write})", body]
                            when :block then ["", "[1].each { |first, value = #{write}| #{body} }"]
                            when :lambda then ["", "->(value = #{write}) { #{body} }.call"]
                            end
    source << <<~SRC
      def seed#{i}
        @x#{i} = 2
      end
      def run#{i}#{signature}
        #{expression}
      end
      def read#{i}
        @x#{i}
      end
    SRC
  end
  source << "end\n"
end

def measure(source, klass, gamma, observations)
  translator = klass.new(hypotheses: gamma)
  program = translator.translate(source)
  checker = Sigfactory::Semantics::IvarChecker.new
  fields = checker.check_program_lean(program, hypotheses: gamma)
  readers = checker.check_results_lean(program, hypotheses: gamma, translator: translator)
  counts = Hash.new(0)
  observations.each_with_index do |kind, i|
    results = { field: fields.fetch(["Shop", "@x#{i}"]).types, reader: readers.fetch(["Shop", "read#{i}"]) }
    results.each do |query, types|
      status = if types.nil? then :unknown
               elsif types.include?(kind) then :covered
               else :missed
               end
      counts[[query, status]] += 1
    end
  end
  p [klass.name, gamma.size, program.havocs.size, counts]
end

def observe(source, cases)
  scope = Module.new
  scope.module_eval(source)
  cases.each_with_index.map do |(_, _, value), i|
    shop = scope.const_get(:Shop).new
    shop.public_send("seed#{i}")
    shop.public_send("run#{i}")
    observed = shop.public_send("read#{i}")
    raise unless observed == value

    KINDS.fetch(observed.class)
  end
end

forms = %i[positional keyword block]
[forms, forms + [:lambda]].each do |kinds|
  cases = kinds.product(["", "nil", "value"], [nil, false, "pear", :red, 9])
  original = fixture(cases, false)
  filled = fixture(cases, true)
  observations = observe(original, cases)
  raise unless observations == observe(filled, cases)

  puts "#{cases.size} cases"
  measure(original, Sigfactory::Semantics::Translator, [], observations)
  gamma = kinds.include?(:lambda) ? GAMMA : []
  measure(original, Sigfactory::Semantics::Translator, gamma, observations) unless gamma.empty?
  measure(original, WithEntryWrites, gamma, observations)
  measure(filled, WithEntryWrites, gamma, observations)
end

source = <<~'SRC'
  class Shop
    def run
      @x0 = 2
      @x1 = 2
      begin
        1 / 0
      rescue (begin
        @x0 = "pear"
        ZeroDivisionError
      end) => @x1
        nil
      end
    end
    def read0 = @x0
    def read1 = @x1
  end
SRC
scope = Module.new
scope.module_eval(source)
shop = scope.const_get(:Shop).new
shop.run
raise unless shop.read0 == "pear" && shop.read1.is_a?(ZeroDivisionError)

puts "Rescue class expression and target"
[Sigfactory::Semantics::Translator, WithEntryWrites].each do |klass|
  measure(source, klass, [], [:str, :ZeroDivisionError])
end
