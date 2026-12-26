# frozen_string_literal: true

require "tmpdir"
require "fileutils"
require_relative "../../lib/sigfactory/parameters"

# Synthetic observations. A clean, pinned bound method on the same object
# is the dispatch witness here. A production caller needs all receivers.
module PrimitiveSendReplay
  extend self
  Param = Data.define(:kind)
  Target = Data.define(:parameters)
  Site = Data.define(:name, :arguments, :spread, :keywords)
  API = Sigfactory::Parameters
  DISPATCH = %i[send public_send __send__].freeze

  def source_count(expression)
    source = "class Harness; def probe(...); #{expression}; end; end"
    raise unless Prism.parse(source).success?
    names = API.names_in("probe.rb", source).select { %w[dynamic public].include?(_1.how) }
    raise unless names.one?
    names.first.passes
  end

  def run
    guards = ["import PrimitiveSend", "open Sigfactory Sigfactory.PrimitiveSend"]
    cases = {
      "" => [0, 0, false, 0], "a" => [1, 0, false, 0],
      "a, b = 1, c" => [1, 1, false, 1], "a, *xs, b" => [1, 0, true, 1],
      "a = 1, b" => [0, 1, false, 1], "*xs" => [0, 0, true, 0]
    }
    observed = 0
    cases.each do |args, shape|
      { "" => ".hash", "**nil" => ".forbid", "k:" => '(.named ["k"] [] false)',
        "k: 1" => '(.named [] ["k"] false)' }.each do |kw, mode|
        signature = [args, kw].reject(&:empty?).join(", ")
        klass = Class.new
        klass.class_eval("def target(#{signature}); @entered = true; end")
        target = Target.new(klass.instance_method(:target).parameters.map { |k, _| Param.new(k.to_s) })
        DISPATCH.each do |dispatcher|
          (0..4).each do |n|
            obj = klass.new
            bound = obj.method(dispatcher)
            raise unless bound.owner == (dispatcher == :__send__ ? BasicObject : Kernel) && !bound.source_location
            expression = "#{dispatcher}(selector#{', 1' * n})"
            count = source_count(expression)
            site = Site.new(dispatcher.to_s, Array.new(n + 1), nil, {})
            raise unless count == n && API.passed(site) == n
            begin
              bound.call(:target, *Array.new(n, 1))
            rescue ArgumentError
              # An entry marker distinguishes arity failure from a body exception.
            end
            entered = obj.instance_variable_defined?(:@entered)
            # With an argument the name may be `send` itself, which takes the
            # first one for a name, so the count refuses no method there.
            raise unless API.accepts?(target, count) == (count.positive? || entered)
            guards << "#guard keep [.primitive] (.direct 0 #{Array.new(n, 1).inspect}) ⟨#{shape.join(', ')}⟩ #{mode} == #{entered}"
            observed += 1
          end
        end
      end
    end
    { "send(selector, *xs)" => :spread, "send(...)" => :forwarded,
      "method(selector)" => :delayed, "send(selector, k: 1)" => :keywords }.each do |src, form|
      raise unless source_count(src).nil?
      guards << "#guard keep [.primitive] .#{form} ⟨1,0,false,0⟩ .hash"
    end
    obj = Class.new { def target(x) = x }.new
    original = obj.method(:send)
    obj.define_singleton_method(:send) { |name| super(name, "added") }
    raise unless obj.method(:send) != original && obj.send(:target) == "added"
    raise unless source_count("send(selector)") == 0
    guards << "#guard keep [.unknown] (.direct 0 []) ⟨1,0,false,0⟩ .hash"
    guards << "#guard keep [] (.direct 0 []) ⟨1,0,false,0⟩ .hash"
    Dir.mktmpdir do |dir|
      FileUtils.cp(%w[Positionals NewBinding PrimitiveSend].map { |n| File.join(__dir__, "#{n}.lean") }, dir)
      file = File.join(dir, "Compare.lean")
      File.write(file, guards.join("\n"))
      runner = File.expand_path("../../bin/lean-run", __dir__)
      raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
    end
    puts "#{observed} direct observations and #{guards.size - observed - 2} conservative checks passed"
  end
end

PrimitiveSendReplay.run if $PROGRAM_NAME == __FILE__
