# frozen_string_literal: true

require_relative "rescue_runtime"

module RescueRuntime
  # Start before loading the trusted target. Only observe its class body.
  class Lexical
    def initialize(file, owner_name, selector)
      @file = File.realpath(file)
      @name = owner_name
      @selector = selector
      @events = []
      @compiled = []
      @trace = TracePoint.new(:script_compiled, :class, :end) do |tp|
        if tp.event == :script_compiled
          root = tp.instruction_sequence
          next unless root.absolute_path && File.identical?(@file, root.absolute_path)

          root.each_child do |scope|
            next unless scope.label == "<class:#{@name}>" && scope.to_a[9] == :class

            scope.each_child do |body|
              @compiled << body if body.label == @selector.to_s && body.to_a[9] == :method
            end
          end
          next
        end
        next unless tp.path && File.identical?(@file, tp.path)
        next unless tp.self.is_a?(Class) && tp.self.name == @name

        nesting = tp.binding.eval("::Module.nesting")
        @events << [tp.event, tp.self, nesting, implementation(tp.self)]
      rescue StandardError
        @failed = true
      end
    end

    def implementation(owner)
      method = owner.instance_method(@selector)
      RubyVM::InstructionSequence.of(method) if method.owner.equal?(owner)
    rescue NameError
      nil
    end

    def during_load(&block)
      @trace.enable(&block)
    end

    def capture(owner)
      missing = { status: :unconfirmed, reason: :lexical }
      return missing if @failed || @events.size != 2 || @events.map(&:first) != [:class, :end]
      return missing unless @events.all? do |_, scope, nesting, _|
        scope.equal?(owner) && nesting.size == 1 && nesting.first.equal?(owner)
      end

      before, after = @events.map(&:last)
      return missing unless after && !before.equal?(after) && implementation(owner).equal?(after)

      return { status: :unconfirmed, reason: :origin } unless @compiled.one? && @compiled.first.equal?(after)

      report = RescueRuntime.capture(@file, owner, @selector)
      return missing unless implementation(owner).equal?(after)
      return report unless report[:status] == :collected

      report.merge(schema: 3, origin: :compiled_child, lexical: :top_level_definition)
    end
  end
end
