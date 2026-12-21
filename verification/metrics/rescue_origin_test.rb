# frozen_string_literal: true

require_relative "rescue_lexical"
require_relative "rescue_replay"
require "tmpdir"

class OriginExample; end

Dir.mktmpdir do |dir|
  file = File.join(dir, "fixture.rb")
  File.write(file, <<~TEXT)
    class OriginExample
      def check
        raise ::IOError
      rescue ArgumentError
        1
      rescue IOError
        2
      end
      define_method(:check, @saved) if @saved
    end
  TEXT
  wrapper = Module.new
  wrapper.const_set(:OriginExample, OriginExample)
  wrapper.const_set(:ArgumentError, IOError)
  load file, wrapper
  old = OriginExample.instance_method(:check)
  OriginExample.send(:remove_method, :check)

  watch = -> { RescueRuntime::Lexical.new(file, "OriginExample", :check) }
  normal = watch.call
  normal.during_load { load file }
  report = normal.capture(OriginExample)
  raise report.inspect unless report[:origin] == :compiled_child && OriginExample.new.check == 2
  stale = JSON.parse(JSON.generate(report)).reject { |k, _| k == "origin" }
  begin
    RescueReplay.guard(stale, file, "OriginExample", "check")
    raise "missing origin accepted"
  rescue ArgumentError
    # Older lexical reports must be recaptured.
  end

  OriginExample.instance_variable_set(:@saved, old)
  restored = watch.call
  restored.during_load { load file }
  raise unless OriginExample.new.check == 1
  raise unless RescueRuntime.capture(file, OriginExample, :check)[:pairs] == [:candidate]
  raise unless restored.capture(OriginExample) == { status: :unconfirmed, reason: :origin }
end
puts "restored foreign method and absent origin rejected"
