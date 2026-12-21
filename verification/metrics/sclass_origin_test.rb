# frozen_string_literal: true

require_relative "rescue_lexical"
require "tmpdir"

module OriginSpace; end

Dir.mktmpdir do |dir|
  file = File.join(dir, "scope.rb")
  File.write(file, <<~TEXT)
    class OriginSpace::Example
      NAME = :outer
      def self.direct = NAME
      class << self
        NAME = :inner
        def sample = NAME
      end
    end
    module OriginSpace::Helper
      class << self
        def sample = 1
      end
    end
    class OriginDuplicate
      def self.sample = 2
      class << self
        def sample = 3
      end
    end
    class OriginReopen
      class << self
        def sample = 4
      end
      class << self
        def other = 5
      end
    end
  TEXT
  names = %w[OriginSpace::Example OriginSpace::Helper OriginDuplicate OriginReopen]
  pins = names.map { |name| RescueRuntime::Lexical.new(file, name, :sample, side: :singleton) }
  pins.reverse.reduce(-> { load file }) { |inner, pin| -> { pin.during_load(&inner) } }.call
  raise unless OriginSpace::Example.direct == :outer && OriginSpace::Example.sample == :inner
  names.zip(pins).each_with_index do |(name, pin), index|
    row = pin.origin(Object.const_get(name))
    if index != 2
      raise row.inspect unless row[:status] == :observed && row[:shape] == :singleton_body
    else
      raise unless row[:status] == :unconfirmed
    end
  end
  raise unless MethodOrigin.screen(file).tally == { direct_self: 1, singleton_body: 4, duplicate: 2 }
  raise unless pins.first.capture(OriginSpace::Example)[:reason] == :side
  OriginSpace::Example.define_singleton_method(:sample) { :inner }
  raise unless pins.first.origin(OriginSpace::Example)[:status] == :unconfirmed
end
puts "singleton scope and redefinition checked"
