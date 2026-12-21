# frozen_string_literal: true

require_relative "rescue_lexical"
require_relative "rescue_replay"
require "tmpdir"

Dir.mktmpdir do |dir|
  file = File.join(dir, "fixture.rb")
  File.write(file, <<~RUBY)
    class LexicalFixture
      def check
        raise ::IOError
      rescue ArgumentError
        1
      rescue IOError
        2
      end
    end
  RUBY
  watch = -> { RescueRuntime::Lexical.new(file, "LexicalFixture", :check) }
  pin = watch.call
  pin.during_load { load file }
  plain = pin.capture(LexicalFixture)
  raise plain.inspect unless plain[:schema] == 3 && LexicalFixture.new.check == 2
  row = JSON.parse(JSON.generate(plain))
  guard = RescueReplay.guard(row, file, "LexicalFixture", "check")
  SelectorReplay.verify(["import RescueReplay", "open Sigfactory.RescueReplay", guard])
  raise unless watch.call.capture(LexicalFixture)[:status] == :unconfirmed

  wrapper = Module.new
  wrapper.const_set(:LexicalFixture, LexicalFixture)
  wrapper.const_set(:ArgumentError, IOError)
  wrapped = watch.call
  wrapped.during_load { load file, wrapper }
  raise unless LexicalFixture.new.check == 1
  old = RescueRuntime.capture(file, LexicalFixture, :check)
  raise unless old[:pairs] == [:candidate] && old[:source] == plain[:source]
  raise unless wrapped.capture(LexicalFixture)[:reason] == :lexical
  raise unless pin.capture(LexicalFixture)[:reason] == :lexical

  again = watch.call
  again.during_load { load file }
  raise unless again.capture(LexicalFixture)[:schema] == 3
end
puts "lexical shadow, missing observation and stale pin rejected"
