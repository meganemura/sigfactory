# frozen_string_literal: true

require_relative "rescue_runtime"
require "tmpdir"

Dir.mktmpdir do |dir|
  file = File.join(dir, "sample.rb")
  source = <<~RUBY
    class LoadedExample
      def check
        raise ArgumentError
      rescue ArgumentError
        1
      rescue IOError
        2
      end
    end
  RUBY
  File.write(file, source)
  load file
  capture = -> { RescueRuntime.capture(file, LoadedExample, :check) }
  initial = capture.call
  raise initial.inspect unless initial[:schema] == 2 && initial[:code] == :iseq_match
  location = LoadedExample.instance_method(:check).source_location
  edited = source.sub("rescue ArgumentError", "rescue RuntimeError")
  File.write(file, edited)
  raise unless capture.call[:reason] == :code
  load file
  raise unless capture.call[:status] == :collected
  raise unless capture.call[:source] != initial[:source]
  LoadedExample.class_eval("def check; 42; end", file, location.last)
  raise unless LoadedExample.instance_method(:check).source_location == location
  raise unless capture.call[:reason] == :code
  raise unless LoadedExample.new.check == 42
end
puts "matched, stale, reloaded and same-line replacement checked"
