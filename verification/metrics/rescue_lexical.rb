# frozen_string_literal: true

require_relative "rescue_runtime"
require_relative "method_origin"

module RescueRuntime
  # Start before loading the trusted target. Only observe its class body.
  class Lexical
    def initialize(file, owner_name, selector, side: :instance)
      raise ArgumentError unless %i[instance singleton].include?(side)
      @side = side
      @file = File.realpath(file)
      @name = owner_name
      @selector = selector
      @digest = Digest::SHA256.file(@file).hexdigest
      tree = Prism.parse_file(@file)
      sites = MethodOrigin.sites(tree.value).select { |s| s.owner == @name && s.selector == @selector && s.side == @side }
      @site = sites.first if tree.success? && sites.one?
      @events = []
      @inner = []
      @compiled = []
      events = [:script_compiled, :class, :end]
      events << :line if @site&.singleton_line
      @trace = TracePoint.new(*events) do |tp|
        if tp.event == :script_compiled
          root = tp.instruction_sequence
          next unless root.absolute_path && File.identical?(@file, root.absolute_path)

          @compiled.concat(MethodOrigin.children(root, @site)) if @site
          next
        end
        next if tp.event == :line && tp.lineno != @site.start
        next unless tp.path && File.identical?(@file, tp.path)
        if tp.event == :line
          next unless @events.one? && tp.self.equal?(method_table(@events.first[1]))
          @inner << tp.binding.eval("::Module.nesting")
          next
        end
        next unless tp.self.is_a?(Module) && tp.self.name == @name

        nesting = tp.binding.eval("::Module.nesting")
        @events << [tp.event, tp.self, nesting, implementation(tp.self)]
      rescue StandardError
        @failed = true
      end
    end

    def method_table(owner)
      @side == :singleton ? Kernel.instance_method(:singleton_class).bind_call(owner) : owner
    end

    def implementation(owner)
      owner = method_table(owner)
      method = Module.instance_method(:instance_method).bind_call(owner, @selector)
      RubyVM::InstructionSequence.of(method) if method.owner.equal?(owner)
    rescue NameError
      nil
    end

    def during_load(&block)
      @trace.enable(&block)
    end

    def origin(owner)
      missing = { status: :unconfirmed, reason: :lexical }
      return missing if !@site || @failed || @events.size != 2 || @events.map(&:first) != [:class, :end]
      return missing unless @events.all? do |_, scope, nesting, _|
        scope.equal?(owner) && nesting.size == 1 && nesting.first.equal?(owner)
      end

      before, after = @events.map(&:last)
      return missing unless after && !before.equal?(after) && implementation(owner).equal?(after)

      return { status: :unconfirmed, reason: :origin } unless @compiled.one? && @compiled.first.equal?(after)

      table = method_table(owner)
      if @site.singleton_line
        return missing unless @inner.one?
        nesting = @inner.first
        return missing unless nesting.size == 2 && nesting.first.equal?(table) && nesting.last.equal?(owner)
      end
      current = Module.instance_method(:instance_method).bind_call(table, @selector)
      return missing unless current.original_name == @selector && current.owner.equal?(table)
      return missing unless Digest::SHA256.file(@file).hexdigest == @digest
      compiled = RubyVM::InstructionSequence.compile_file(current.source_location.first)
      expected = MethodOrigin.children(compiled, @site)
      return missing unless expected.one? && Marshal.dump(expected.first.to_a) == Marshal.dump(after.to_a)
      return missing unless implementation(owner).equal?(after)

      { status: :observed, source: @digest, shape: @site.shape, side: @side, owner: @name, selector: @selector }
    rescue StandardError, SyntaxError
      { status: :unconfirmed, reason: :origin }
    end

    def capture(owner)
      return { status: :unconfirmed, reason: :side } unless @side == :instance
      evidence = origin(owner)
      return evidence unless evidence[:status] == :observed
      missing = { status: :unconfirmed, reason: :drift }
      after = @compiled.first
      report = RescueRuntime.capture(@file, owner, @selector)
      return missing if report[:status] == :collected && report[:source] != @digest
      return missing unless implementation(owner).equal?(after)
      return report unless report[:status] == :collected

      report.merge(schema: 3, origin: :compiled_child, lexical: :top_level_definition)
    end
  end
end
